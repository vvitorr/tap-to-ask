import base64
import json

import httpx

from .base import SYSTEM_PROMPT, Message, sniff_mime

URL = "https://api.groq.com/openai/v1/chat/completions"


class GroqProvider:
    def __init__(self, api_key: str, model: str):
        self._key, self._model = api_key, model

    async def stream(self, history: list[Message], question: str, images: list[bytes]):
        content = [
            {"type": "image_url", "image_url": {"url": f"data:{sniff_mime(i)};base64,{base64.b64encode(i).decode()}"}}
            for i in images
        ] + [{"type": "text", "text": question}]
        messages = [{"role": "system", "content": SYSTEM_PROMPT}]
        messages += [{"role": m.role, "content": m.text} for m in history]
        messages.append({"role": "user", "content": content})
        body = {"model": self._model, "messages": messages, "stream": True}
        async with httpx.AsyncClient(timeout=60) as client:
            async with client.stream(
                "POST", URL, json=body, headers={"Authorization": f"Bearer {self._key}"}
            ) as r:
                r.raise_for_status()
                async for line in r.aiter_lines():
                    if line.startswith("data: ") and line != "data: [DONE]":
                        choices = json.loads(line[6:]).get("choices") or [{}]  # usage chunks have none
                        delta = choices[0].get("delta", {}).get("content")
                        if delta:
                            yield delta
