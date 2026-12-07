#!/usr/bin/env python3
"""Smoke-test the web GIS button with touch and mouse input.

The local release build is routed through the production origin so Google's
authorized-origin check still applies while Flutter assets come from disk.
"""

from __future__ import annotations

import argparse
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread
from typing import Any
from urllib.parse import urlsplit

from playwright.sync_api import Browser, BrowserType, sync_playwright


BUTTON_SELECTOR = 'div[role="button"][aria-label^="Sign in with Google"]'
IFRAME_SELECTOR = 'iframe[title="Sign in with Google Button"]'


class QuietStaticHandler(SimpleHTTPRequestHandler):
    """Serve the Flutter release without adding request noise to the result."""

    def log_message(self, format: str, *args: Any) -> None:
        del format, args


def serve_build(build_dir: Path) -> tuple[ThreadingHTTPServer, str]:
    def handler(*args: Any, **kwargs: Any) -> QuietStaticHandler:
        return QuietStaticHandler(*args, directory=str(build_dir), **kwargs)

    server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
    Thread(target=server.serve_forever, daemon=True).start()
    return server, f"http://127.0.0.1:{server.server_port}"


def launch(browser_type: BrowserType, executable_path: str | None) -> Browser:
    options: dict[str, Any] = {"headless": True}
    if executable_path:
        options["executable_path"] = executable_path
    return browser_type.launch(**options)


def route_local_build(route: Any, origin: str, local_origin: str) -> None:
    requested = route.request.url
    if requested == origin or requested.startswith(f"{origin}/"):
        parsed = urlsplit(requested)
        local_url = f"{local_origin}{parsed.path or '/'}"
        if parsed.query:
            local_url += f"?{parsed.query}"
        response = route.fetch(url=local_url)
        route.fulfill(response=response)
        return
    route.continue_()


def open_google_popup(
    browser: Browser,
    origin: str,
    local_origin: str,
    context_options: dict[str, Any],
    timeout_ms: int,
) -> str:
    context = browser.new_context(**context_options)
    context.route(
        "**/*",
        lambda route: route_local_build(route, origin, local_origin),
    )
    page = context.new_page()
    try:
        page.goto(f"{origin}/", wait_until="domcontentloaded", timeout=timeout_ms)
        page.locator(IFRAME_SELECTOR).wait_for(state="visible", timeout=timeout_ms)
        if context_options.get("has_touch"):
            # GIS adds an accessible overlay over the iframe on touch layouts;
            # the host document receives this role=button event.
            button = page.locator(BUTTON_SELECTOR)
        else:
            # Desktop layouts keep the clickable role=button inside the GIS
            # iframe, so target it through the frame rather than the overlay.
            button = page.frame_locator(IFRAME_SELECTOR).locator('[role="button"]')
        button.wait_for(state="visible", timeout=timeout_ms)
        with context.expect_page(timeout=timeout_ms) as popup_info:
            if context_options.get("has_touch"):
                button.tap(timeout=timeout_ms)
            else:
                button.click(timeout=timeout_ms)
        popup = popup_info.value
        try:
            popup.wait_for_url("**://accounts.google.com/**", timeout=timeout_ms)
            popup_host = urlsplit(popup.url).hostname
            if popup_host != "accounts.google.com":
                raise AssertionError(f"unexpected Google popup host: {popup_host}")
            return popup_host
        finally:
            popup.close()
    finally:
        context.close()


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--build-dir",
        type=Path,
        default=Path("build/web"),
        help="Flutter web release directory (default: build/web)",
    )
    parser.add_argument(
        "--origin",
        default="https://happynotes.shukelabs.com",
        help="Authorized Google OAuth origin (default: production)",
    )
    parser.add_argument(
        "--timeout-ms",
        type=int,
        default=15_000,
        help="Per-step browser timeout (default: 15000)",
    )
    parser.add_argument(
        "--webkit-executable",
        help="Optional Playwright WebKit runner path for an existing browser cache",
    )
    parser.add_argument(
        "--chromium-executable",
        help="Optional Chromium executable path for an existing browser cache",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    build_dir = args.build_dir.resolve()
    if not (build_dir / "index.html").is_file():
        raise SystemExit(f"release build not found: {build_dir}")

    origin = args.origin.rstrip("/")
    if urlsplit(origin).scheme not in {"http", "https"}:
        raise SystemExit(f"origin must be http(s): {origin}")

    server, local_origin = serve_build(build_dir)
    try:
        with sync_playwright() as playwright:
            cases = [
                (
                    "webkit-touch",
                    playwright.webkit,
                    playwright.devices["iPhone 13"],
                    args.webkit_executable,
                ),
                (
                    "chromium-touch",
                    playwright.chromium,
                    playwright.devices["iPhone 13"],
                    args.chromium_executable,
                ),
                (
                    "chromium-mouse",
                    playwright.chromium,
                    {"viewport": {"width": 1280, "height": 800}},
                    args.chromium_executable,
                ),
            ]
            for name, browser_type, context_options, executable_path in cases:
                browser = launch(browser_type, executable_path)
                try:
                    popup_url = open_google_popup(
                        browser,
                        origin,
                        local_origin,
                        context_options,
                        args.timeout_ms,
                    )
                finally:
                    browser.close()
                print(f"PASS {name}: popup={popup_url}")
    finally:
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    main()
