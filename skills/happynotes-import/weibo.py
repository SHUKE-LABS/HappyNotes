#!/usr/bin/env python3
"""Convert a Konano/weibo_archive export into HappyNotes import notes."""

from __future__ import annotations

from argparse import ArgumentParser
from datetime import datetime
import json
from pathlib import Path
from typing import Any, Mapping
from zipfile import ZipFile

try:
    from .common import ImportNote, load_json, render_weibo_text, stable_fallback_id
except ImportError:  # pragma: no cover - used when invoked as a script
    from common import ImportNote, load_json, render_weibo_text, stable_fallback_id


WEIBO_TIMEZONE = "Asia/Shanghai"
WEIBO_DATE_FORMAT = "%a %b %d %H:%M:%S %z %Y"


def _load_export(path: Path) -> Any:
    if path.suffix.lower() != ".zip":
        return load_json(path)
    with ZipFile(path) as archive:
        candidates = [name for name in archive.namelist() if Path(name).name == "posts.json"]
        if not candidates:
            raise ValueError("the Weibo archive does not contain posts.json")
        with archive.open(candidates[0]) as handle:
            return json.load(handle)


def _posts_from_export(data: Any) -> list[Mapping[str, Any]]:
    if isinstance(data, list):
        posts = data
    elif isinstance(data, Mapping) and isinstance(data.get("posts"), list):
        posts = data["posts"]
    else:
        raise ValueError("the Weibo export must contain a posts list")
    return [post for post in posts if isinstance(post, Mapping)]


def _parse_created_at(value: Any) -> datetime:
    if not isinstance(value, str) or not value.strip():
        raise ValueError("a Weibo post has no created_at timestamp")
    value = value.strip()
    try:
        return datetime.strptime(value, WEIBO_DATE_FORMAT)
    except ValueError:
        # Keep a useful fallback for archives produced under a different locale
        # while retaining the required offset-aware representation.
        from email.utils import parsedate_to_datetime

        parsed = parsedate_to_datetime(value)
        if parsed.tzinfo is None:
            raise ValueError("the Weibo timestamp has no timezone offset")
        return parsed


def _post_text(post: Mapping[str, Any]) -> str:
    longtext = post.get("longtext")
    if isinstance(longtext, Mapping):
        for key in ("longTextContent", "content", "text"):
            if longtext.get(key):
                return render_weibo_text(longtext[key])
    elif longtext:
        return render_weibo_text(longtext)

    # m.weibo.cn keeps the HTML anchors in `text`; `raw_text` is the plain
    # display copy and must only be the fallback.
    for key in ("text", "raw_text", "content"):
        if post.get(key):
            return render_weibo_text(post[key])
    return ""


def parse_posts(data: Any) -> list[ImportNote]:
    notes: list[ImportNote] = []
    for post in _posts_from_export(data):
        content = _post_text(post)
        if not content or content.strip() == "转发微博":
            continue
        published_at = _parse_created_at(post.get("created_at"))
        raw_id = post.get("id") or post.get("mid")
        source_id = (
            f"weibo:{raw_id}"
            if raw_id is not None
            else stable_fallback_id("weibo", post)
        )
        notes.append(
            ImportNote(
                source_id=source_id,
                content=content,
                published_at=published_at,
                timezone_id=WEIBO_TIMEZONE,
            )
        )
    return sorted(notes, key=lambda note: (note.published_at, note.source_id))


def parse_file(path: Path) -> list[ImportNote]:
    return parse_posts(_load_export(path))


def main(argv: list[str] | None = None) -> int:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="posts.json or a Weibo archive.zip")
    args = parser.parse_args(argv)
    notes = parse_file(args.input.expanduser())
    print(f"parsed {len(notes)} Weibo notes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
