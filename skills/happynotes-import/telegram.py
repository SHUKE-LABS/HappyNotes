#!/usr/bin/env python3
"""Convert a Telegram Desktop JSON export into HappyNotes import notes."""

from __future__ import annotations

from argparse import ArgumentParser
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Mapping

try:
    from .common import ImportNote, load_json, render_telegram_text, stable_fallback_id
except ImportError:  # pragma: no cover - used when invoked as a script
    from common import ImportNote, load_json, render_telegram_text, stable_fallback_id


def _parse_timestamp(message: Mapping[str, Any]) -> datetime:
    unix_time = message.get("date_unixtime")
    if unix_time not in (None, ""):
        try:
            return datetime.fromtimestamp(int(float(str(unix_time))), tz=timezone.utc)
        except (TypeError, ValueError, OverflowError, OSError) as error:
            raise ValueError("a Telegram message has an invalid date_unixtime") from error

    raw_date = message.get("date")
    if not isinstance(raw_date, str) or not raw_date:
        raise ValueError("a Telegram message has no date")
    normalized = raw_date[:-1] + "+00:00" if raw_date.endswith("Z") else raw_date
    try:
        parsed = datetime.fromisoformat(normalized)
    except ValueError as error:
        raise ValueError("a Telegram message has an invalid date") from error
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def _messages_from_export(data: Any) -> tuple[Any, list[Mapping[str, Any]]]:
    if not isinstance(data, Mapping) or not isinstance(data.get("messages"), list):
        raise ValueError("the Telegram export must contain a messages list")
    chat_id = data.get("id", "unknown")
    messages = [item for item in data["messages"] if isinstance(item, Mapping)]
    return chat_id, messages


def parse_export(data: Any) -> list[ImportNote]:
    chat_id, messages = _messages_from_export(data)
    notes: list[ImportNote] = []
    for index, message in enumerate(messages):
        if message.get("type", "message") != "message":
            continue
        content = render_telegram_text(message.get("text", ""), message.get("text_entities", []))
        if not content:
            continue
        published_at = _parse_timestamp(message)
        message_id = message.get("id")
        if message_id is None:
            source_id = stable_fallback_id("telegram", message)
        else:
            source_id = f"telegram:{chat_id}:{message_id}"
        notes.append(
            ImportNote(
                source_id=source_id,
                content=content,
                published_at=published_at,
                timezone_id="UTC",
            )
        )
    return sorted(notes, key=lambda note: (note.published_at, note.source_id))


def parse_file(path: Path) -> list[ImportNote]:
    return parse_export(load_json(path))


def main(argv: list[str] | None = None) -> int:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="Telegram Desktop JSON export")
    args = parser.parse_args(argv)
    notes = parse_file(args.input.expanduser())
    print(f"parsed {len(notes)} Telegram notes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
