import json

import pytest
from fastapi.testclient import TestClient

from app.main import create_app, get_provider

JPEG = b"\xff\xd8\xff\xe0" + b"0" * 100
CTX = json.dumps({"detections": [{"label": "cup", "confidence": 0.9, "box": [0.1, 0.1, 0.2, 0.2]}], "selected_index": 0})


class FakeProvider:
    def __init__(self):
        self.calls = []

    async def stream(self, history, question, images):
        self.calls.append((list(history), question, images))
        for d in ["Ol", "á"]:
            yield d


@pytest.fixture
def setup():
    provider = FakeProvider()
    app = create_app()
    app.dependency_overrides[get_provider] = lambda: provider
    return TestClient(app), provider


def post(client, question="o que é isto?", crop=JPEG, session="s1", **kw):
    return client.post(
        "/ask",
        data={"session_id": session, "question": question, "context": CTX},
        files={"crop": ("c.jpg", crop, "image/jpeg")},
        **kw,
    )


@pytest.mark.parametrize("language,rule", [("en-US", "Answer in English."), ("pt-PT", "Responde em português de Portugal."),
                                           (None, "Responde em português de Portugal."), ("xx", "Responde em português de Portugal."),
                                           ("en", "Answer in English."), ("en-GB", "Answer in English.")])
def test_ask_adds_the_language_rule_from_the_setting(setup, language, rule):
    client, provider = setup
    data = {"session_id": "s1", "question": "what is this?", "context": CTX}
    if language:
        data["language"] = language
    client.post("/ask", data=data, files={"crop": ("c.jpg", JPEG, "image/jpeg")})
    assert provider.calls[0][1].endswith(rule)


def test_ask_streams_deltas_then_done(setup):
    client, _ = setup
    r = post(client)
    assert r.status_code == 200
    assert r.headers["content-type"].startswith("text/event-stream")
    events = [l[6:] for l in r.text.splitlines() if l.startswith("data: ")]
    assert [json.loads(e)["delta"] for e in events[:-1]] == ["Ol", "á"]
    assert events[-1] == "[DONE]"


def test_second_call_with_same_session_sees_history(setup):
    client, provider = setup
    post(client, question="primeira")
    post(client, question="segunda")
    assert provider.calls[0][0] == []
    h = provider.calls[1][0]
    assert [(m.role, m.text) for m in h] == [("user", "primeira"), ("assistant", "Olá")]


def test_empty_question_returns_422_and_provider_not_called(setup):
    client, provider = setup
    assert post(client, question="   ").status_code == 422
    assert provider.calls == []


def test_non_image_crop_returns_422(setup):
    client, provider = setup
    assert post(client, crop=b"not an image").status_code == 422
    assert provider.calls == []


def test_image_over_4MB_returns_413(setup):
    client, provider = setup
    assert post(client, crop=JPEG + b"0" * (4 * 1024 * 1024)).status_code == 413
    assert provider.calls == []


def test_unknown_provider_env_fails_at_startup(monkeypatch):
    monkeypatch.setenv("LLM_PROVIDER", "bogus")
    with pytest.raises(ValueError):
        with TestClient(create_app()):
            pass


def test_empty_stream_emits_error_and_is_not_saved():
    class Empty(FakeProvider):
        async def stream(self, history, question, images):
            self.calls.append((list(history), question, images))
            return
            yield

    provider = Empty()
    app = create_app()
    app.dependency_overrides[get_provider] = lambda: provider
    client = TestClient(app)
    r = post(client, question="primeira")
    events = [l[6:] for l in r.text.splitlines() if l.startswith("data: ")]
    assert "error" in json.loads(events[0]) and events[-1] == "[DONE]"
    post(client, question="segunda")
    assert provider.calls[1][0] == []


def test_oversized_question_returns_422_and_provider_not_called(setup):
    client, provider = setup
    assert post(client, question="x" * 2001).status_code == 422
    assert provider.calls == []


def test_session_store_drops_the_least_recently_used_session():
    from app.sessions import SessionStore

    store = SessionStore(max_sessions=2)
    store.append("a", "q", "r")
    store.append("b", "q", "r")
    store.append("a", "q2", "r2")  # a is now the most recent
    store.append("c", "q", "r")  # evicts b
    assert store.history("b") == [] and len(store.history("a")) == 4 and len(store.history("c")) == 2
