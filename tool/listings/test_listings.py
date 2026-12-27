#!/usr/bin/env python3
"""Checks of the listing tools that need no app and no staging server."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from PIL import Image, ImageChops

from compose_screenshots import compose, load_json

HERE = Path(__file__).resolve().parent


class FakeApi(BaseHTTPRequestHandler):
    """The zh account has a Mastodon account. Every request is recorded."""

    requests: list[tuple[str, str]] = []

    def answer(self) -> None:
        length = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(length) or "{}")
        self.requests.append((self.command, self.path))
        data: object = []
        if self.path == "/Account/Login":
            data = {"token": body["username"]}
        elif self.path == "/mastodonUserAccount/getAll":
            data = [{"id": 1}] if self.headers["Authorization"].endswith("-zh") else []
        payload = json.dumps({"successful": True, "data": data}).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    do_GET = do_POST = do_DELETE = answer

    def log_message(self, *args: object) -> None:
        pass


def run_seeder(api: str) -> subprocess.CompletedProcess[str]:
    with tempfile.TemporaryDirectory() as output:
        return subprocess.run(
            [sys.executable, str(HERE / "seed_capture_account.py"), "--api", api]
            + ["--username", "capture", "--photo-base-url", "http://127.0.0.1:1"]
            + ["--output-dir", output],
            env=os.environ | {"LISTING_PASSWORD": "not-a-real-password"},
            capture_output=True,
            text=True,
            timeout=30,
        )


class SeederTest(unittest.TestCase):
    def test_a_sync_account_stops_the_seeder_before_any_write(self) -> None:
        FakeApi.requests.clear()
        server = ThreadingHTTPServer(("127.0.0.1", 0), FakeApi)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            result = run_seeder(f"http://127.0.0.1:{server.server_port}")
        finally:
            server.shutdown()
            server.server_close()

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("capture-zh has a sync account", result.stderr)
        self.assertIn(("GET", "/mastodonUserAccount/getAll"), FakeApi.requests)
        writes = {request for request in FakeApi.requests if request[0] != "GET"}
        self.assertEqual(writes, {("POST", "/Account/Login")})

    def test_a_production_host_is_refused(self) -> None:
        result = run_seeder("https://happynotes-api.shukebeta.com")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refusing happynotes-api.shukebeta.com", result.stderr)


class ComposeTest(unittest.TestCase):
    def test_a_new_caption_changes_only_the_band(self) -> None:
        settings = load_json("profiles.json")
        for name, profile in settings["profiles"].items():
            band = profile["bandHeight"]
            height = profile["height"] - band - profile.get("statusBarHeight", 0)
            raw = Image.linear_gradient("L").resize((profile["width"], height)).convert("RGBA")
            first, second = (
                compose(raw, profile, caption, settings["band"])
                for caption in ("One note leads to another.", "Another caption, a longer one.")
            )
            with self.subTest(profile=name):
                box = ImageChops.difference(first, second).getbbox()
                self.assertIsNotNone(box)
                self.assertLessEqual(box[3], band)


if __name__ == "__main__":
    unittest.main()
