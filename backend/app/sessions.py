from collections import OrderedDict

from .llm.base import Message

MAX_MESSAGES = 20  # per session: the last 10 questions and answers
MAX_SESSIONS = 200  # least recently used sessions are dropped beyond this


class SessionStore:
    # shortcut: in memory, lost on restart; move to Redis if several server processes are ever needed
    def __init__(self, max_sessions: int = MAX_SESSIONS):
        self._data: OrderedDict[str, list[Message]] = OrderedDict()
        self._max = max_sessions

    def history(self, session_id: str) -> list[Message]:
        return list(self._data.get(session_id, []))

    def append(self, session_id: str, user: str, assistant: str) -> None:
        msgs = self._data.setdefault(session_id, [])
        self._data.move_to_end(session_id)
        msgs += [Message("user", user), Message("assistant", assistant)]
        del msgs[:-MAX_MESSAGES]
        while len(self._data) > self._max:
            self._data.popitem(last=False)
