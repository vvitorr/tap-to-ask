import asyncio
import base64
import io
import json
import wave

import httpx
import pytest
from fastapi.testclient import TestClient

from app.main import create_app, get_tts
from app.tts import GeminiTTS, make_tts, wav

PCM = b"\x01\x00" * 480  # 20 ms of 24 kHz mono 16-bit


class FakeTTS:
    def __init__(self, fail=False):
        self.calls, self.fail = [], fail

    async def speak(self, text):
        self.calls.append(text)
        if self.fail:
            raise RuntimeError("boom")
        return wav(PCM)


def client(tts):
    app = create_app()
    app.dependency_overrides[get_tts] = lambda: tts
    return TestClient(app)


def test_wav_is_24khz_mono_16bit():
    with wave.open(io.BytesIO(wav(PCM))) as w:
        assert (w.getframerate(), w.getnchannels(), w.getsampwidth(), w.getnframes()) == (24000, 1, 2, 480)


def test_tts_returns_wav_for_text():
    fake = FakeTTS()
    r = client(fake).post("/tts", json={"text": "  Olá mundo  "})
    assert r.status_code == 200 and r.headers["content-type"] == "audio/wav"
    assert r.content.startswith(b"RIFF") and fake.calls == ["Olá mundo"]


@pytest.mark.parametrize("text", ["", "   ", "x" * 2001])
def test_tts_rejects_empty_or_oversized_text(text):
    assert client(FakeTTS()).post("/tts", json={"text": text}).status_code == 422


def test_tts_503_when_not_configured():
    assert client(None).post("/tts", json={"text": "oi"}).status_code == 503


def test_tts_502_when_provider_fails_without_leaking_details():
    r = client(FakeTTS(fail=True)).post("/tts", json={"text": "oi"})
    assert r.status_code == 502 and "boom" not in r.text


def test_make_tts_needs_gemini_key():
    assert make_tts({}) is None
    assert isinstance(make_tts({"GEMINI_API_KEY": "k"}), GeminiTTS)


def test_gemini_tts_request_and_parse():
    seen = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["url"], seen["key"], seen["body"] = str(request.url), request.headers["x-goog-api-key"], json.loads(request.content)
        part = {"inlineData": {"mimeType": "audio/L16;rate=24000", "data": base64.b64encode(PCM).decode()}}
        return httpx.Response(200, json={"candidates": [{"content": {"parts": [part]}}]})

    tts = GeminiTTS("KEY", ["m-tts"], "Kore", transport=httpx.MockTransport(handler))
    assert asyncio.run(tts.speak("Olá")) == wav(PCM)
    assert "m-tts:generateContent" in seen["url"] and seen["key"] == "KEY"
    cfg = seen["body"]["generationConfig"]
    assert cfg["responseModalities"] == ["AUDIO"]
    assert cfg["speechConfig"]["voiceConfig"]["prebuiltVoiceConfig"]["voiceName"] == "Kore"


def test_gemini_tts_keeps_a_wav_response_as_is():
    ready = wav(PCM)
    part = {"inlineData": {"mimeType": "audio/wav", "data": base64.b64encode(ready).decode()}}
    transport = httpx.MockTransport(lambda r: httpx.Response(200, json={"candidates": [{"content": {"parts": [part]}}]}))
    assert asyncio.run(GeminiTTS("K", ["m"], "v", transport=transport).speak("oi")) == ready  # not wrapped twice


def test_gemini_tts_tries_the_next_model_when_one_is_over_quota():
    seen = []

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append(request.url.path)
        if "lite" in request.url.path:
            return httpx.Response(429, json={"error": {"status": "RESOURCE_EXHAUSTED"}})
        part = {"inlineData": {"mimeType": "audio/l16", "data": base64.b64encode(PCM).decode()}}
        return httpx.Response(200, json={"candidates": [{"content": {"parts": [part]}}]})

    tts = GeminiTTS("K", ["m-lite", "m-full"], "v", transport=httpx.MockTransport(handler))
    assert asyncio.run(tts.speak("oi")) == wav(PCM)
    assert [p.split("/")[-1].split(":")[0] for p in seen] == ["m-lite", "m-full"]


def test_gemini_tts_fails_when_every_model_is_over_quota():
    transport = httpx.MockTransport(lambda r: httpx.Response(429, json={}))
    with pytest.raises(RuntimeError):
        asyncio.run(GeminiTTS("K", ["a", "b"], "v", transport=transport).speak("oi"))


def test_gemini_tts_does_not_retry_other_errors():
    calls = []
    transport = httpx.MockTransport(lambda r: (calls.append(1), httpx.Response(400, json={}))[1])
    with pytest.raises(httpx.HTTPStatusError):
        asyncio.run(GeminiTTS("K", ["a", "b"], "v", transport=transport).speak("oi"))
    assert len(calls) == 1


def test_gemini_tts_raises_without_audio_part():
    transport = httpx.MockTransport(lambda r: httpx.Response(200, json={"candidates": [{"content": {"parts": [{"text": "x"}]}}]}))
    with pytest.raises(ValueError):
        asyncio.run(GeminiTTS("K", ["m"], "v", transport=transport).speak("oi"))


def test_gemini_tts_skips_an_exhausted_model_until_the_cooldown_ends():
    seen, now = [], [0.0]

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append(request.url.path.split("/")[-1].split(":")[0])
        if seen[-1] == "m-lite":
            return httpx.Response(429, json={})
        part = {"inlineData": {"mimeType": "audio/l16", "data": base64.b64encode(PCM).decode()}}
        return httpx.Response(200, json={"candidates": [{"content": {"parts": [part]}}]})

    tts = GeminiTTS("K", ["m-lite", "m-full"], "v", transport=httpx.MockTransport(handler), cooldown=60, clock=lambda: now[0])
    asyncio.run(tts.speak("a"))
    asyncio.run(tts.speak("b"))  # lite is in cooldown: straight to full
    assert seen == ["m-lite", "m-full", "m-full"]
    now[0] = 61
    asyncio.run(tts.speak("c"))  # cooldown over: lite is tried again
    assert seen[3:] == ["m-lite", "m-full"]


@pytest.mark.parametrize("failure", ["network", 404, 502])
def test_gemini_tts_falls_back_on_network_errors_and_retired_or_failing_models(failure):
    seen = []

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append(request.url.path)
        if "first" in request.url.path:
            if failure == "network":
                raise httpx.ConnectTimeout("slow", request=request)
            return httpx.Response(failure, json={})
        part = {"inlineData": {"mimeType": "audio/l16", "data": base64.b64encode(PCM).decode()}}
        return httpx.Response(200, json={"candidates": [{"content": {"parts": [part]}}]})

    tts = GeminiTTS("K", ["first", "second"], "v", transport=httpx.MockTransport(handler))
    assert asyncio.run(tts.speak("oi")) == wav(PCM)
    assert len(seen) == 2


def test_raw_pcm_that_happens_to_start_with_riff_is_still_wrapped():
    pcm = b"RIFF" + b"\x00" * 96  # not a WAV: no WAVE marker
    part = {"inlineData": {"mimeType": "audio/l16", "data": base64.b64encode(pcm).decode()}}
    transport = httpx.MockTransport(lambda r: httpx.Response(200, json={"candidates": [{"content": {"parts": [part]}}]}))
    assert asyncio.run(GeminiTTS("K", ["m"], "v", transport=transport).speak("oi")) == wav(pcm)
