import json
import logging
import os
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.responses import Response, StreamingResponse
from pydantic import BaseModel, Field, ValidationError

from .llm.base import LLMProvider
from .llm.factory import make_provider
from .schemas import AskContext
from .sessions import SessionStore
from .tts import TTS, make_tts

MAX_IMAGE_BYTES = 4 * 1024 * 1024
MAX_QUESTION_CHARS = 2000  # OCR questions carry the recognised text
MAX_CONTEXT_CHARS = 20_000
MAGIC = (b"\xff\xd8\xff", b"\x89PNG")
log = logging.getLogger("app")


LANGUAGE_RULE = {"pt": "Responde em português de Portugal.", "en": "Answer in English."}


def language_rule(language: str) -> str:
    """Any English locale (en, en-US, en-GB) answers in English; everything else in European Portuguese."""
    return LANGUAGE_RULE["en" if language.lower().startswith("en") else "pt"]


class TTSRequest(BaseModel):
    text: str = Field(min_length=1, max_length=2000)


def get_provider(request: Request) -> LLMProvider:
    return request.app.state.provider


def get_tts(request: Request) -> TTS | None:
    return getattr(request.app.state, "tts", None)


async def read_image(f: UploadFile, name: str) -> bytes:
    data = await f.read(MAX_IMAGE_BYTES + 1)
    if len(data) > MAX_IMAGE_BYTES:
        raise HTTPException(413, f"{name} exceeds 4 MB")
    if not data.startswith(MAGIC):
        raise HTTPException(422, f"{name} must be a JPEG or PNG image")
    return data


def sse(payload: dict | str) -> str:
    return f"data: {payload if isinstance(payload, str) else json.dumps(payload)}\n\n"


def create_app() -> FastAPI:
    @asynccontextmanager
    async def lifespan(app: FastAPI):
        app.state.provider = make_provider(os.environ)  # raises ValueError on bad config
        app.state.tts = make_tts(os.environ)  # None without GEMINI_API_KEY: /tts answers 503
        yield
        if app.state.tts is not None:
            await app.state.tts.aclose()

    app = FastAPI(lifespan=lifespan)
    app.state.sessions = SessionStore()

    @app.get("/health")
    def health():
        return {"status": "ok"}

    @app.post("/tts")
    async def tts(body: TTSRequest, tts: TTS | None = Depends(get_tts)):
        text = body.text.strip()
        if not text:
            raise HTTPException(422, "text must not be empty")
        if tts is None:
            raise HTTPException(503, "TTS is not configured")
        try:
            audio = await tts.speak(text)
        except Exception as e:  # generic message to the client; the log has the detail (the key is in a header, never in it)
            log.error("tts failed: %s: %s", type(e).__name__, e)
            raise HTTPException(502, "TTS failed")
        return Response(audio, media_type="audio/wav")

    @app.post("/ask")
    async def ask(
        request: Request,
        session_id: str = Form(..., min_length=1, max_length=128),
        question: str = Form(..., max_length=MAX_QUESTION_CHARS),
        context: str = Form("{}", max_length=MAX_CONTEXT_CHARS),
        language: str = Form("pt-PT", max_length=16),
        crop: UploadFile = File(...),
        frame: UploadFile | None = File(None),
        provider: LLMProvider = Depends(get_provider),
    ):
        question = question.strip()
        if not question:
            raise HTTPException(422, "question must not be empty")
        try:
            ctx = AskContext.model_validate_json(context)
        except ValidationError:
            raise HTTPException(422, "context is not valid JSON for detections")
        images = [await read_image(crop, "crop")]
        if frame is not None and frame.filename:
            images.append(await read_image(frame, "frame"))

        sessions: SessionStore = request.app.state.sessions
        history = sessions.history(session_id)
        # The user's language setting wins over the history, so a switch applies to the very next answer.
        prompt = f"{ctx.as_text()}\n\nPergunta: {question}\n\n{language_rule(language)}"

        async def events():
            parts: list[str] = []
            try:
                async for delta in provider.stream(history, prompt, images):
                    parts.append(delta)
                    yield sse({"delta": delta})
            except Exception as e:  # message deliberately generic: no key/stack in the stream
                log.error("provider failed: %s", type(e).__name__)
                yield sse({"error": "Não foi possível obter resposta do modelo."})
            else:
                answer = "".join(parts)
                if answer.strip():
                    sessions.append(session_id, question, answer)
                else:  # e.g. safety block: empty text would poison the history (providers reject it)
                    yield sse({"error": "O modelo não devolveu resposta."})
            yield sse("[DONE]")

        return StreamingResponse(events(), media_type="text/event-stream")

    return app


app = create_app()
