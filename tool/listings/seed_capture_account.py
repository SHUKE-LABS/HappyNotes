#!/usr/bin/env python3
"""Fill the disposable staging capture accounts with the notes of notes.json.

One account per language: $LISTING_USERNAME-en and $LISTING_USERNAME-zh. Every
note an account already has is deleted first, so this only talks to staging or
to this machine. It writes nothing when an account has a sync account.

The result is one JSON file per language with what the capture test needs.
"""

from __future__ import annotations

import argparse
import calendar
import json
import os
import re
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

STAGING_API = "https://staging-happynotes-api.dev.shukebeta.com"
TIMEZONE = "Pacific/Auckland"
MAX_USERNAME = 20
SYNC_LISTS = (
    "telegramSettings",
    "mastodonUserAccount",
    "fanfouUserAccount",
    "emberUserAccount",
)
# All 60 notes fit on one page, so no page buttons cover the notes.
SETTINGS = {
    "pageSize": "60",
    "markdownIsEnabled": "1",
    "privateNoteOnlyIsEnabled": "1",
    "timezone": TIMEZONE,
}


class SeedError(Exception):
    pass


def check_host(api: str) -> None:
    host = urllib.parse.urlsplit(api).hostname
    allowed = {"127.0.0.1", "localhost", urllib.parse.urlsplit(STAGING_API).hostname}
    if host not in allowed:
        raise SeedError(f"refusing {host}: only staging or this machine may be seeded")


class Api:
    def __init__(self, base: str) -> None:
        self.base = base
        self.token = ""

    def call(self, method: str, path: str, body: dict | None = None):
        headers = {"Content-Type": "application/json"}
        if self.token:
            headers["Authorization"] = f"Bearer {self.token}"
        request = urllib.request.Request(
            self.base + path,
            method=method,
            headers=headers,
            data=None if body is None else json.dumps(body).encode(),
        )
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                result = json.load(response)
        except urllib.error.HTTPError as error:
            raise SeedError(f"{method} {path} returned HTTP {error.code}") from error
        if not result.get("successful"):
            raise SeedError(f"{method} {path} failed: {result.get('message')}")
        return result.get("data")

    def sign_in(self, username: str, password: str) -> None:
        account = {"username": username, "password": password}
        try:
            data = self.call("POST", "/Account/Login", account)
        except SeedError:
            email = {"email": f"{username}@example.invalid"}
            data = self.call("POST", "/Account/Register", account | email)
        self.token = data["token"]


def resolve_time(when: str, today: date) -> datetime:
    """Turn "-5y 10:30", "-3m 20:15", "-1d 07:10" or "2020-02-02 14:20" into a time."""
    day_text, time_text = when.split(" ")
    relative = re.fullmatch(r"(-?\d+)([ymd])", day_text)
    if not relative:
        day = date.fromisoformat(day_text)
    elif relative[2] == "d":
        day = today + timedelta(days=int(relative[1]))
    else:
        months = int(relative[1]) * (12 if relative[2] == "y" else 1)
        year, month = divmod(today.year * 12 + today.month - 1 + months, 12)
        last = calendar.monthrange(year, month + 1)[1]
        day = date(year, month + 1, min(today.day, last))
    return datetime.fromisoformat(f"{day} {time_text}")


def require_no_sync(api: Api, username: str) -> None:
    for name in SYNC_LISTS:
        if api.call("GET", f"/{name}/getAll"):
            raise SeedError(f"{username} has a sync account ({name}); nothing was written")


def delete_notes(api: Api) -> None:
    while notes := api.call("GET", "/Notes/MyLatest/100/1")["dataList"]:
        for note in notes:
            api.call("DELETE", f"/Note/Delete/{note['id']}")


def open_account(username: str, args: argparse.Namespace, password: str) -> Api:
    api = Api(args.api)
    api.sign_in(username, password)
    require_no_sync(api, username)
    return api


def seed(language: str, username: str, api: Api, args: argparse.Namespace, data: dict) -> dict:
    delete_notes(api)
    for name, value in SETTINGS.items():
        api.call("POST", "/settings/upsert", {"settingName": name, "settingValue": value})

    note_ids: dict[str, int] = {}
    texts: dict[str, str] = {}
    for note in data["notes"]:
        when = resolve_time(note["when"], args.date)
        text = note[language]
        texts[note["when"]] = re.split(r"\n|\{", text)[0]
        photo = f"![image]({args.photo_base_url}/{note.get('photo')}.jpg)"
        if "photo" in note and "{photo}" not in text:
            text += "\n\n{photo}"
        text = text.replace("{photo}", photo)
        for name, note_id in note_ids.items():
            text = text.replace(f"{{{name}}}", f"@{note_id}")
        created = api.call(
            "POST",
            "/api/NoteV2",
            {
                "content": text,
                "isPrivate": note.get("private", False),
                "isMarkdown": True,
                "publishDateTime": when.strftime("%Y-%m-%d %H:%M:%S"),
                "timezoneId": TIMEZONE,
            },
        )
        if "id" in note:
            note_ids[note["id"]] = created["id"]

    memory = next(n["when"] for n in data["notes"] if n["when"].startswith(data["memory"]))
    return {
        "username": username,
        "language": language,
        "memoryText": texts[memory],
        "photoDay": data["photoDay"],
        "dayPage": str(args.date - timedelta(days=1)),
        "linkedNoteId": note_ids[data["linked"]],
        "tag": data["tag"][language],
        "query": data["query"][language],
        "searchText": data["searchText"][language],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--api", default=STAGING_API)
    parser.add_argument("--username", required=True)
    parser.add_argument("--photo-base-url", required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument(
        "--date",
        type=date.fromisoformat,
        default=datetime.now(ZoneInfo(TIMEZONE)).date(),
        help="the day of the capture; the relative dates of notes.json count from it",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    password = os.environ.get("LISTING_PASSWORD")
    if not password:
        raise SystemExit("listing seed: LISTING_PASSWORD is required")
    data = json.loads(Path(__file__).with_name("notes.json").read_text("utf-8"))
    languages = sorted(data["query"])
    try:
        check_host(args.api)
        if len(args.username) + 3 > MAX_USERNAME:
            raise SeedError(f"the username may have {MAX_USERNAME - 3} characters at most")
        with ThreadPoolExecutor() as pool:
            # Both accounts pass the sync check before either is written to.
            names = [f"{args.username}-{language}" for language in languages]
            apis = list(pool.map(lambda name: open_account(name, args, password), names))
            results = list(
                pool.map(lambda *account: seed(*account, args, data), languages, names, apis)
            )
    except (SeedError, urllib.error.URLError) as error:
        raise SystemExit(f"listing seed: {error}") from error

    args.output_dir.mkdir(parents=True, exist_ok=True)
    for result in results:
        path = args.output_dir / f"seed-{result['language']}.json"
        path.write_text(json.dumps(result, ensure_ascii=False, indent=2), "utf-8")
        print(f"listing seed: {result['username']}: {len(data['notes'])} notes")


if __name__ == "__main__":
    main()
