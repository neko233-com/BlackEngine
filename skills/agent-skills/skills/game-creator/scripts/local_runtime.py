"""Reusable local storage and scoped, post-commit notifications (Python 3.9+)."""
import sqlite3
from dataclasses import dataclass
from typing import Callable, Optional, Protocol, Tuple


class Conflict(Exception):
    """Reload the winning revision before retrying the same command."""


class Slots(Protocol):
    def load(self, slot: str) -> Tuple[int, Optional[str]]: ...
    def commit(self, slot: str, expected: int, payload: str) -> int: ...


class SQLiteSlots:
    """One opaque document per slot. A missing slot has revision zero."""

    def __init__(self, connection: sqlite3.Connection):
        self.db = connection
        self.db.execute("""
            CREATE TABLE IF NOT EXISTS checkpoints (
                slot TEXT PRIMARY KEY, revision INTEGER NOT NULL CHECK(revision > 0),
                payload TEXT NOT NULL
            )""")

    def load(self, slot):
        row = self.db.execute(
            "SELECT revision, payload FROM checkpoints WHERE slot = ?", (slot,)
        ).fetchone()
        return row if row is not None else (0, None)

    def commit(self, slot, expected, payload):
        # Use a dedicated connection. Competing first writes also check the revision.
        with self.db:
            if expected == 0:
                result = self.db.execute(
                    "INSERT INTO checkpoints VALUES (?, 1, ?) ON CONFLICT(slot) DO NOTHING",
                    (slot, payload))
            else:
                result = self.db.execute(
                    "UPDATE checkpoints SET revision = revision + 1, payload = ? "
                    "WHERE slot = ? AND revision = ?", (payload, slot, expected))
            if result.rowcount != 1:
                raise Conflict(slot)
        return expected + 1


@dataclass(frozen=True)
class Event:
    scope: str
    event_id: str
    kind: str
    target: str
    commit_ms: int


class Events:
    """Per-session ordered fan-out. Only cosmetic listeners belong here."""

    def __init__(self, scope: str):
        self.scope = scope
        self._listeners = {}
        self._dispatching = False

    @property
    def dispatching(self):
        return self._dispatching

    def subscribe(self, handler: Callable[[Event], None]):
        if handler in self._listeners:
            raise ValueError("already subscribed")
        token = object()
        self._listeners[handler] = token

        def unsubscribe():
            if self._listeners.get(handler) is token:
                del self._listeners[handler]
        return unsubscribe

    def publish(self, event: Event):
        if event.scope != self.scope or self._dispatching:
            raise ValueError("wrong scope or nested dispatch")
        failures = []
        self._dispatching = True
        try:
            for listener, token in tuple(self._listeners.items()):
                if self._listeners.get(listener) is not token:
                    continue
                try:
                    listener(event)
                except Exception as exc:
                    # Report observer failures separately. The write already succeeded.
                    failures.append(str(exc))
        finally:
            self._dispatching = False
        return failures
