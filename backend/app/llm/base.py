from collections.abc import AsyncIterator
from dataclasses import dataclass
from typing import Literal, Protocol

SYSTEM_PROMPT = (
    "És um assistente visual. Responde na língua da pergunta (português de Portugal se for "
    "português), de forma curta (uma a três frases). Usa a lista de deteções fornecida como contexto, mas confia "
    "primeiro na imagem. Nunca inventes o que não consegues ver; se não tiveres certeza, "
    "di-lo."
)


@dataclass
class Message:
    role: Literal["user", "assistant"]
    text: str


class LLMProvider(Protocol):
    def stream(self, history: list[Message], question: str, images: list[bytes]) -> AsyncIterator[str]: ...


def sniff_mime(data: bytes) -> str:
    return "image/png" if data.startswith(b"\x89PNG") else "image/jpeg"
