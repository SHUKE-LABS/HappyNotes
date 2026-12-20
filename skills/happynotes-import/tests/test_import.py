from __future__ import annotations

from contextlib import redirect_stderr, redirect_stdout
from datetime import datetime, timezone
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch


SKILL_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SKILL_DIR))

import telegram  # noqa: E402
import upload  # noqa: E402
import weibo  # noqa: E402


FIXTURES = Path(__file__).parent / "fixtures"


class ImporterTests(unittest.TestCase):
    def test_weibo_preserves_links_and_original_instant(self) -> None:
        notes = weibo.parse_file(FIXTURES / "weibo_posts.json")

        self.assertEqual([note.source_id for note in notes], ["weibo:weibo-1", "weibo:weibo-2"])
        self.assertEqual(notes[0].publish_datetime, "2011-05-02 10:11:46")
        self.assertEqual(
            notes[0].published_at.astimezone(timezone.utc),
            datetime(2011, 5, 2, 2, 11, 46, tzinfo=timezone.utc),
        )
        self.assertEqual(
            notes[0].content,
            "晨光 [哈哈] [微博链接](<https://example.com/weibo>)",
        )
        self.assertEqual(notes[1].content, "完整内容 [长文链接](<https://example.com/long>)")

    def test_telegram_uses_date_unixtime_and_restores_links(self) -> None:
        notes = telegram.parse_file(FIXTURES / "telegram_export.json")

        self.assertEqual([note.source_id for note in notes], ["telegram:777:1", "telegram:777:2"])
        self.assertEqual(notes[0].publish_datetime, "2020-01-01 00:00:00")
        self.assertEqual(
            notes[0].published_at,
            datetime(2020, 1, 1, tzinfo=timezone.utc),
        )
        self.assertIn("[带链接](<https://example.com/telegram>)", notes[0].content)
        self.assertIn("[https://example.com](<https://example.com>)", notes[1].content)

    def test_dry_run_does_not_need_credentials_or_write_state(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            state = Path(directory) / "state.json"
            output = io.StringIO()
            with patch.object(upload, "HappyNotesClient", side_effect=AssertionError("network")):
                with redirect_stdout(output):
                    result = upload.main(
                        [
                            "weibo",
                            str(FIXTURES / "weibo_posts.json"),
                            "--state-file",
                            str(state),
                            "--dry-run",
                        ]
                    )
            self.assertEqual(result, 0)
            self.assertIn("2 new notes", output.getvalue())
            self.assertFalse(state.exists())

    def test_upload_state_is_idempotent_and_never_contains_credentials(self) -> None:
        password = "password-that-must-not-appear"
        token = "bearer-token-that-must-not-appear"
        calls: list[tuple[dict[str, object], str]] = []

        class FakeClient:
            def __init__(self, base_url: str) -> None:
                self.base_url = base_url

            def login(self, username: str, supplied_password: str) -> str:
                self.credentials = (username, supplied_password)
                return token

            def create_note(self, payload: dict[str, object], supplied_token: str) -> str:
                calls.append((payload, supplied_token))
                return str(len(calls))

        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            credentials = root / "credentials.json"
            credentials.write_text(
                json.dumps({"username": "reader", "password": password}),
                encoding="utf-8",
            )
            state = root / "state.json"
            stdout = io.StringIO()
            stderr = io.StringIO()
            args = [
                "weibo",
                str(FIXTURES / "weibo_posts.json"),
                "--credentials-file",
                str(credentials),
                "--state-file",
                str(state),
                "--interval",
                "0",
            ]
            with patch.object(upload, "HappyNotesClient", FakeClient):
                with redirect_stdout(stdout), redirect_stderr(stderr):
                    self.assertEqual(upload.main(args), 0)
                    self.assertEqual(upload.main(args), 0)

            self.assertEqual(len(calls), 2)
            self.assertTrue(all(payload["isPrivate"] is True for payload, _ in calls))
            self.assertEqual(calls[0][0]["timezoneId"], "Asia/Shanghai")
            state_text = state.read_text(encoding="utf-8")
            combined_output = stdout.getvalue() + stderr.getvalue() + state_text
            self.assertNotIn(password, combined_output)
            self.assertNotIn(token, combined_output)

    def test_failed_login_does_not_echo_credentials(self) -> None:
        password = "failed-login-password"
        token = "failed-login-token"

        class FailingClient:
            def __init__(self, base_url: str) -> None:
                pass

            def login(self, username: str, supplied_password: str) -> str:
                raise upload.ApiError("HappyNotes login failed")

        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            credentials = root / "credentials.json"
            credentials.write_text(
                json.dumps({"username": "reader", "password": password}),
                encoding="utf-8",
            )
            state = root / "state.json"
            stdout = io.StringIO()
            stderr = io.StringIO()
            with patch.object(upload, "HappyNotesClient", FailingClient):
                with redirect_stdout(stdout), redirect_stderr(stderr):
                    result = upload.main(
                        [
                            "weibo",
                            str(FIXTURES / "weibo_posts.json"),
                            "--credentials-file",
                            str(credentials),
                            "--state-file",
                            str(state),
                            "--interval",
                            "0",
                        ]
                    )
            self.assertEqual(result, 1)
            combined_output = stdout.getvalue() + stderr.getvalue()
            self.assertNotIn(password, combined_output)
            self.assertNotIn(token, combined_output)
            self.assertFalse(state.exists())


if __name__ == "__main__":
    unittest.main()
