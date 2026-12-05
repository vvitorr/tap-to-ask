from .llm.base import Message

MAX_MESSAGES = 20


class SessionStore:
    # shortcut: in-memory, never evicts sessions, upgrade to TTL/Redis if the server runs long
    def __init__(self):
        self._data: dict[str, list[Message]] = {}

    def history(self, session_id: str) -> list[Message]:
        return list(self._data.get(session_id, []))

    def append(self, session_id: str, user: str, assistant: str) -> None:
        msgs = self._data.setdefault(session_id, [])
        msgs += [Message("user", user), Message("assistant", assistant)]
        del msgs[:-MAX_MESSAGES]
