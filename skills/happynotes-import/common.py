#!/usr/bin/env python3
"""Shared data and rendering helpers for the HappyNotes import skill."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from html.parser import HTMLParser
import json
from pathlib import Path
import re
from typing import Any, Iterable, Mapping, Sequence
from urllib.parse import parse_qs, urlparse
from zoneinfo import ZoneInfo


DATETIME_FORMAT = "%Y-%m-%d %H:%M:%S"


@dataclass(frozen=True)
class ImportNote:
    """A source note before it is sent to the HappyNotes API."""

    source_id: str
    content: str
    published_at: datetime
    timezone_id: str
    is_markdown: bool = True

    @property
    def publish_datetime(self) -> str:
        local_time = self.published_at.astimezone(ZoneInfo(self.timezone_id))
        return local_time.strftime(DATETIME_FORMAT)

    def to_payload(self) -> dict[str, Any]:
        return {
            "content": self.content,
            "isPrivate": True,
            "isMarkdown": self.is_markdown,
            "publishDateTime": self.publish_datetime,
            "timezoneId": self.timezone_id,
        }


def load_json(path: Path) -> Any:
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def stable_fallback_id(prefix: str, value: Mapping[str, Any]) -> str:
    encoded = json.dumps(
        value,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    import hashlib

    return f"{prefix}:{hashlib.sha256(encoded).hexdigest()}"


def clean_text(value: str) -> str:
    value = value.replace("\r\n", "\n").replace("\r", "\n")
    value = re.sub(r"[ \t]+\n", "\n", value)
    value = re.sub(r"\n{3,}", "\n\n", value)
    return value.strip()


def _escape_markdown_label(value: str) -> str:
    return value.replace("\\", "\\\\").replace("]", "\\]")


def markdown_link(label: str, href: str) -> str:
    label = _escape_markdown_label(label.strip()) or href
    return f"[{label}](<{href}>)"


def _restore_weibo_href(href: str) -> str:
    parsed = urlparse(href)
    if parsed.hostname in {"weibo.cn", "www.weibo.cn", "m.weibo.cn"} and parsed.path == "/sinaurl":
        target = parse_qs(parsed.query).get("u", [""])[0]
        if target.startswith(("http://", "https://")):
            return target
    return href


class _WeiboHtmlParser(HTMLParser):
    _BLOCK_TAGS = {"div", "li", "p", "tr"}

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.parts: list[str] = []
        self._links: list[tuple[int, str]] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        tag = tag.lower()
        if tag == "br":
            self.parts.append("\n")
        elif tag in self._BLOCK_TAGS:
            self.parts.append("\n")
        elif tag == "img":
            alt = dict(attrs).get("alt") or ""
            if alt:
                self.parts.append(alt)
        elif tag == "a":
            href = dict(attrs).get("href") or ""
            self._links.append((len(self.parts), href))

    def handle_endtag(self, tag: str) -> None:
        tag = tag.lower()
        if tag == "a" and self._links:
            start, href = self._links.pop()
            label = "".join(self.parts[start:])
            del self.parts[start:]
            restored_href = _restore_weibo_href(href)
            if restored_href.startswith(("http://", "https://")):
                self.parts.append(markdown_link(label, restored_href))
            else:
                self.parts.append(label)
        elif tag in self._BLOCK_TAGS:
            self.parts.append("\n")

    def handle_data(self, data: str) -> None:
        self.parts.append(data)


def render_weibo_text(value: Any) -> str:
    if value is None:
        return ""
    if not isinstance(value, str):
        value = str(value)
    parser = _WeiboHtmlParser()
    parser.feed(value)
    parser.close()
    return clean_text("".join(parser.parts))


def _utf16_boundaries(value: str) -> dict[int, int]:
    boundaries = {0: 0}
    units = 0
    for index, character in enumerate(value, start=1):
        units += len(character.encode("utf-16-le")) // 2
        boundaries[units] = index
    return boundaries


def _entity_slice(value: str, offset: Any, length: Any) -> tuple[int, int] | None:
    try:
        offset_int = int(offset)
        length_int = int(length)
    except (TypeError, ValueError):
        return None
    if offset_int < 0 or length_int < 0:
        return None

    boundaries = _utf16_boundaries(value)
    end_units = offset_int + length_int
    if offset_int in boundaries and end_units in boundaries:
        return boundaries[offset_int], boundaries[end_units]
    if offset_int + length_int <= len(value):
        return offset_int, offset_int + length_int
    return None


def _render_telegram_entity(segment: str, entity: Mapping[str, Any]) -> str:
    entity_type = str(entity.get("type", ""))
    href = entity.get("href")
    if not isinstance(href, str) or not href.startswith(("http://", "https://")):
        if entity_type == "link" and segment.startswith(("http://", "https://")):
            href = segment
        else:
            return segment
    if entity_type in {"link", "text_link", "url", "text_url"}:
        return markdown_link(segment, href)
    return segment


def _render_string_with_entities(
    value: str, entities: Sequence[Mapping[str, Any]]
) -> str:
    rendered: list[str] = []
    cursor = 0
    for entity in sorted(entities, key=lambda item: int(item.get("offset", 0))):
        position = _entity_slice(value, entity.get("offset"), entity.get("length"))
        if position is None:
            continue
        start, end = position
        if start < cursor or end < start:
            continue
        rendered.append(value[cursor:start])
        rendered.append(_render_telegram_entity(value[start:end], entity))
        cursor = end
    rendered.append(value[cursor:])
    return "".join(rendered)


def render_telegram_text(value: Any, entities: Iterable[Mapping[str, Any]] = ()) -> str:
    if isinstance(value, str):
        safe_entities = entities if entities is not None else ()
        return clean_text(_render_string_with_entities(value, list(safe_entities)))
    if not isinstance(value, list):
        return ""

    rendered: list[str] = []
    for piece in value:
        if isinstance(piece, str):
            rendered.append(piece)
            continue
        if not isinstance(piece, Mapping):
            continue
        text = piece.get("text", "")
        if not isinstance(text, str):
            continue
        rendered.append(_render_telegram_entity(text, piece))
    return clean_text("".join(rendered))
