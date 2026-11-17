"""Test doubles: secrets in memory and a reader of the event stream of the agent API."""
from __future__ import annotations

import codecs
import json
from collections.abc import AsyncIterator, Mapping
from typing import Protocol

from claude_code_server.jsontypes import JsonValue
from claude_code_server.vault import SecretError


class FakeSecrets:
    """Secrets in memory. It implements the protocol vault.Secrets."""

    def __init__(self, values: Mapping[str, str]):
        self._values = dict(values)

    def get(self, name: str) -> str:
        try:
            return self._values[name]
        except KeyError:
            raise SecretError(f"no secret '{name}'") from None


class ByteStream(Protocol):
    """A body that gives its bytes in chunks, e.g. ``aiohttp.ClientResponse.content``."""

    def iter_any(self) -> AsyncIterator[bytes]: ...


class Decoder:
    """Collect lines and give complete events as (type, JSON body)."""

    def __init__(self) -> None:
        self._event = ""
        self._data: list[str] = []
        self._buffer = ""

    def feed(self, text: str) -> list[tuple[str, JsonValue]]:
        self._buffer += text
        events: list[tuple[str, JsonValue]] = []
        while (index := self._buffer.find("\n")) >= 0:
            line = self._buffer[:index].rstrip("\r")
            self._buffer = self._buffer[index + 1:]
            event = self._line(line)
            if event is not None:
                events.append(event)
        return events

    def _line(self, line: str) -> tuple[str, JsonValue] | None:
        if line == "":
            if not self._data and not self._event:
                return None
            event, data = self._event or "message", "\n".join(self._data)
            self._event, self._data = "", []
            return event, json.loads(data) if data else None
        if line.startswith(":"):
            return None
        field, _, value = line.partition(":")
        value = value[1:] if value.startswith(" ") else value
        if field == "event":
            self._event = value
        elif field == "data":
            self._data.append(value)
        return None


async def read_events(content: ByteStream) -> AsyncIterator[tuple[str, JsonValue]]:
    """Read events from an aiohttp response body (``response.content``)."""
    decoder = Decoder()
    text = codecs.getincrementaldecoder("utf-8")()
    async for chunk in content.iter_any():
        for event in decoder.feed(text.decode(chunk)):
            yield event
