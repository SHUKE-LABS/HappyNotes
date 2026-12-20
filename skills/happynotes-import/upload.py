#!/usr/bin/env python3
"""Upload Weibo or Telegram exports as private HappyNotes notes."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import tempfile
import sys
import time
from typing import Any, Callable
from urllib.error import HTTPError, URLError
from urllib.parse import urlparse
from urllib.request import Request, urlopen
from zipfile import BadZipFile

try:
    from .common import ImportNote
    from . import telegram, weibo
except ImportError:  # pragma: no cover - used when invoked as a script
    from common import ImportNote
    import telegram
    import weibo


DEFAULT_API_BASE_URL = "https://happynotes-api.shukebeta.com"
STATE_VERSION = 1
PREVIEW_LIMIT = 3
PREVIEW_CONTENT_LIMIT = 300


class UserFacingError(Exception):
    """An error safe to show to the reader without response/request details."""


class ApiError(UserFacingError):
    pass


def _validate_base_url(value: str) -> str:
    parsed = urlparse(value)
    if parsed.scheme not in {"http", "https"} or not parsed.netloc:
        raise UserFacingError("the API base URL must be an http(s) URL")
    return value.rstrip("/")


class HappyNotesClient:
    def __init__(
        self,
        base_url: str,
        opener: Callable[..., Any] | None = None,
        timeout: float = 30.0,
    ) -> None:
        self.base_url = _validate_base_url(base_url)
        self._opener = opener or urlopen
        self._timeout = timeout

    def _post(self, path: str, payload: dict[str, Any], token: str | None = None) -> dict[str, Any]:
        headers = {"Content-Type": "application/json", "Accept": "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"
        request = Request(
            f"{self.base_url}{path}",
            data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        try:
            response = self._opener(request, timeout=self._timeout)
            try:
                body = response.read()
            finally:
                close = getattr(response, "close", None)
                if close is not None:
                    close()
        except HTTPError as error:
            raise ApiError(f"HappyNotes request failed with HTTP {error.code}")
        except (URLError, OSError):
            raise ApiError("HappyNotes request failed")
        try:
            decoded = json.loads(body.decode("utf-8"))
        except (AttributeError, UnicodeDecodeError, json.JSONDecodeError):
            raise ApiError("HappyNotes returned invalid JSON")
        if not isinstance(decoded, dict):
            raise ApiError("HappyNotes returned an invalid response")
        return decoded

    def login(self, username: str, password: str) -> str:
        response = self._post("/account/login", {"username": username, "password": password})
        data = response.get("data")
        if response.get("successful") is not True or not isinstance(data, dict):
            raise ApiError("HappyNotes login failed")
        token = data.get("token")
        if not isinstance(token, str) or not token:
            raise ApiError("HappyNotes login failed")
        return token

    def create_note(self, payload: dict[str, Any], token: str) -> str:
        response = self._post("/api/NoteV2", payload, token=token)
        data = response.get("data")
        if response.get("successful") is not True or not isinstance(data, dict):
            raise ApiError("HappyNotes note creation failed")
        note_id = data.get("id")
        if note_id is None:
            raise ApiError("HappyNotes note creation returned no note ID")
        return str(note_id)


def _credentials_path(explicit: str | None) -> Path | None:
    if explicit:
        return Path(explicit).expanduser()
    from_environment = os.environ.get("HAPPYNOTES_CREDENTIALS_FILE")
    return Path(from_environment).expanduser() if from_environment else None


def _load_credentials(explicit: str | None) -> tuple[str, str]:
    path = _credentials_path(explicit)
    if path is None:
        raise UserFacingError(
            "credentials are required; use --credentials-file or HAPPYNOTES_CREDENTIALS_FILE"
        )
    try:
        with path.open("r", encoding="utf-8") as handle:
            values = json.load(handle)
    except (OSError, ValueError, TypeError):
        raise UserFacingError("could not read the credentials file")
    if not isinstance(values, dict):
        raise UserFacingError("the credentials file must contain username and password")
    username = values.get("username")
    password = values.get("password")
    if not isinstance(username, str) or not username or not isinstance(password, str) or not password:
        raise UserFacingError("the credentials file must contain username and password")
    return username, password


def _default_state_path(input_path: Path) -> Path:
    return input_path.with_name(f"{input_path.name}.happynotes-state.json")


def _load_state(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {"version": STATE_VERSION, "posted": {}}
    try:
        with path.open("r", encoding="utf-8") as handle:
            state = json.load(handle)
    except (OSError, ValueError, TypeError):
        raise UserFacingError("could not read the import state file")
    if not isinstance(state, dict) or not isinstance(state.get("posted", {}), dict):
        raise UserFacingError("the import state file has an invalid format")
    return state


def _save_state(path: Path, state: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary_path: str | None = None
    try:
        descriptor, temporary_path = tempfile.mkstemp(
            prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent)
        )
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            json.dump(state, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
        os.chmod(temporary_path, 0o600)
        os.replace(temporary_path, path)
    except OSError:
        raise UserFacingError("could not write the import state file")
    finally:
        if temporary_path and os.path.exists(temporary_path):
            try:
                os.unlink(temporary_path)
            except OSError:
                pass


def _parse_notes(source: str, input_path: Path) -> list[ImportNote]:
    try:
        if source == "weibo":
            return weibo.parse_file(input_path)
        return telegram.parse_file(input_path)
    except (BadZipFile, OSError, ValueError, TypeError, json.JSONDecodeError):
        raise UserFacingError("could not parse the source export")


def _preview(notes: list[ImportNote], pending: list[ImportNote]) -> None:
    print(f"parsed {len(notes)} notes; {len(pending)} new notes would be uploaded")
    for note in pending[:PREVIEW_LIMIT]:
        content = note.content
        if len(content) > PREVIEW_CONTENT_LIMIT:
            content = f"{content[:PREVIEW_CONTENT_LIMIT]}…"
        print(f"- {note.source_id} {note.publish_datetime} {note.timezone_id}")
        print(content)


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", choices=("weibo", "telegram"))
    parser.add_argument("input", type=Path, help="source export JSON, or a Weibo archive.zip")
    parser.add_argument("--credentials-file", help="local JSON file containing username/password")
    parser.add_argument("--state-file", type=Path, help="local idempotency state file")
    parser.add_argument(
        "--base-url",
        default=os.environ.get("HAPPYNOTES_API_BASE_URL", DEFAULT_API_BASE_URL),
        help="HappyNotes API base URL",
    )
    parser.add_argument("--interval", type=float, default=1.0, help="seconds between uploads")
    parser.add_argument("--dry-run", action="store_true", help="preview without login or upload")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _build_parser().parse_args(argv)
    try:
        if args.interval < 0:
            raise UserFacingError("--interval cannot be negative")
        input_path = args.input.expanduser()
        state_path = (
            args.state_file.expanduser() if args.state_file is not None else _default_state_path(input_path)
        )
        notes = _parse_notes(args.source, input_path)
        state = _load_state(state_path)
        posted = state.setdefault("posted", {})
        pending = [note for note in notes if note.source_id not in posted]

        if args.dry_run:
            _preview(notes, pending)
            return 0
        if not pending:
            print("nothing new to upload")
            return 0

        username, password = _load_credentials(args.credentials_file)
        client = HappyNotesClient(args.base_url)
        token = client.login(username, password)
        del password
        print(f"uploading {len(pending)} private notes")
        for index, note in enumerate(pending):
            note_id = client.create_note(note.to_payload(), token)
            posted[note.source_id] = {"note_id": note_id}
            _save_state(state_path, state)
            print(f"posted {index + 1}/{len(pending)} {note.source_id}")
            if args.interval and index + 1 < len(pending):
                time.sleep(args.interval)
        return 0
    except UserFacingError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("error: interrupted", file=sys.stderr)
        return 130
    except Exception:
        # Never echo an arbitrary exception: a custom transport or a malformed
        # response must not turn credentials or bearer tokens into diagnostics.
        print("error: import failed", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
