import base64
import io
import logging
import time
import wave
from collections.abc import Mapping, Sequence
from typing import Protocol

import httpx

log = logging.getLogger("app")
URL = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
# Fastest first (lite ~2.4 s for a short sentence); the others only when it is over its free quota.
DEFAULT_MODELS = "gemini-3.8-flash-lite-tts,gemini-3.8-flash-tts,gemini-3.1-flash-tts-preview,gemini-2.5-flash-preview-tts"
DEFAULT_VOICE = "Kore"
COOLDOWN_SECONDS = 60  # a model that answered 429/5xx is skipped for this long
SAMPLE_RATE = 24000  # Gemini TTS returns 24 kHz mono 16-bit PCM


class TTS(Protocol):
    async def speak(self, text: str) -> bytes: ...


def wav(pcm: bytes) -> bytes:
    """Wrap raw 16-bit mono PCM in a WAV container so the phone can play it directly."""
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SAMPLE_RATE)
        w.writeframes(pcm)
    return buf.getvalue()


class GeminiTTS:
    """Same Google environment and key as the text model. The language is detected from the text.
    Free-tier quotas are per model: when one answers 429/5xx the next model in `models` is tried."""

    def __init__(self, api_key: str, models: Sequence[str], voice: str, transport: httpx.AsyncBaseTransport | None = None,
                 cooldown: float = COOLDOWN_SECONDS, clock=time.monotonic):
        self._key, self._models, self._voice, self._transport = api_key, list(models), voice, transport
        self._cooldown, self._clock = cooldown, clock
        self._skip_until: dict[str, float] = {}  # model -> time until which it is skipped

    async def speak(self, text: str) -> bytes:
        body = {
            "contents": [{"parts": [{"text": text}]}],
            "generationConfig": {
                "responseModalities": ["AUDIO"],
                "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": self._voice}}},
            },
        }
        async with httpx.AsyncClient(timeout=30, transport=self._transport) as client:
            now = self._clock()
            # Skip models in cooldown, but if all are, try them all rather than fail without asking.
            models = [m for m in self._models if self._skip_until.get(m, 0) <= now] or self._models
            for model in models:
                r = await client.post(URL.format(model=model), json=body, headers={"x-goog-api-key": self._key})
                if r.status_code in (429, 500, 503):
                    log.warning("tts model %s answered %s, skipping it for %ss", model, r.status_code, self._cooldown)
                    self._skip_until[model] = self._clock() + self._cooldown
                    continue
                r.raise_for_status()
                break
            else:
                raise RuntimeError("all TTS models are over quota or unavailable")
        parts = (r.json().get("candidates") or [{}])[0].get("content", {}).get("parts", [])
        data = next((p["inlineData"]["data"] for p in parts if "inlineData" in p), None)
        if not data:  # e.g. blocked content: no audio part
            raise ValueError("no audio in response")
        raw = base64.b64decode(data)
        return raw if raw.startswith(b"RIFF") else wav(raw)  # 3.8 models return a WAV, older ones raw PCM


def make_tts(env: Mapping[str, str]) -> TTS | None:
    """None when there is no Gemini key: /tts then answers 503 and the app falls back to the phone voice."""
    key = env.get("GEMINI_API_KEY", "")
    if not key:
        return None
    models = [m.strip() for m in (env.get("TTS_MODEL") or DEFAULT_MODELS).split(",") if m.strip()]
    return GeminiTTS(key, models, env.get("TTS_VOICE") or DEFAULT_VOICE)
