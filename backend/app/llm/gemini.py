import base64
import json

import httpx

from .base import SYSTEM_PROMPT, Message, sniff_mime

URL = "https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent?alt=sse"


class GeminiProvider:
    def __init__(self, api_key: str, model: str):
        self._key, self._model = api_key, model

    async def stream(self, history: list[Message], question: str, images: list[bytes]):
        contents = [
            {"role": "user" if m.role == "user" else "model", "parts": [{"text": m.text}]} for m in history
        ]
        parts = [{"inline_data": {"mime_type": sniff_mime(i), "data": base64.b64encode(i).decode()}} for i in images]
        contents.append({"role": "user", "parts": parts + [{"text": question}]})
        body = {"system_instruction": {"parts": [{"text": SYSTEM_PROMPT}]}, "contents": contents}
        async with httpx.AsyncClient(timeout=60) as client:
            async with client.stream(
                "POST", URL.format(model=self._model), json=body, headers={"x-goog-api-key": self._key}
            ) as r:
                r.raise_for_status()
                async for line in r.aiter_lines():
                    if line.startswith("data: "):
                        for p in json.loads(line[6:]).get("candidates", [{}])[0].get("content", {}).get("parts", []):
                            if p.get("text"):
                                yield p["text"]
