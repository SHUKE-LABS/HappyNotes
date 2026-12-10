# Linux desktop end-to-end smoke test

This suite drives the Flutter app against a live, isolated HappyNotes.Api run. It covers password login, uploading a PNG through the real image uploader, saving the returned Markdown in a note, finding the note in the list and search results, and deleting it through the list UI.

## Prerequisites

- Flutter 3.50.x (stable) with the Linux desktop toolchain enabled.
- `xvfb-run` and a working Linux desktop build environment (`flutter doctor` should report no Linux desktop blockers).
- A clean, dedicated clone or worktree of this repository. The runner creates `.env` because Flutter assets require it; it refuses to run when `.env` already exists.
- A checked-out HappyNotes.Api repository with its `e2e/up.sh` stack available. The API e2e prerequisites are documented in that repository's `e2e/README.md`.

## Run

Start the API e2e stack, keep its state file, run the Flutter smoke test, then remove exactly that stack:

```bash
api_state="$(cd ../HappyNotes.Api && e2e/up.sh | sed -n 's/^\[e2e\] state file:[[:space:]]*//p' | tail -n 1)"
evidence="$(mktemp -d)"

tool/e2e/run.sh "$api_state" "$evidence"

(cd ../HappyNotes.Api && e2e/down.sh "$api_state")
```

`run.sh` parses the API state file by key; it never sources the file. It requires `E2E_STATE=running`, `E2E_API_URL`, `E2E_UPLOADER_URL`, `E2E_IMAGE_BASE_URL`, and an upload-capable credential pair. API #203 states provide `E2E_ENTITLED_USERNAME` and `E2E_ENTITLED_PASSWORD`; the runner prefers that pair and falls back to the legacy `E2E_SEED_USERNAME` and `E2E_SEED_PASSWORD` keys for older state files. The generated `.env` maps `E2E_API_URL` to `API_BASE_URL`, `E2E_UPLOADER_URL` to `UPLOADER_BASE_URL`, and `E2E_IMAGE_BASE_URL` to `IMG_BASE_URL`; it also sets the smoke note's default visibility to public so the API search index can observe it. The generated `.env` and the per-run HOME/XDG directories are removed when the test exits, including on failure. Do not run it in a developer checkout containing `.env`.

After login, `integration_test/core_smoke_test.dart` sends `integration_test/fixtures/upload_smoke.png` through `ImageService.uploadImage`, verifies the returned Markdown contains the fixture MD5, and saves that Markdown with the unique smoke token. The persisted content is checked through the app's `NotesService` after the note appears in search.

The evidence directory contains `runner.log` and these screenshots under `app/`:

```text
01-login.png
02-note-editor.png
03-image-uploaded.png
04-note-created.png
05-search-results.png
06-note-deleted.png
```

To verify the uploader failure boundary, leave the API running, stop only its `uploader` service, and rerun `tool/e2e/run.sh` with the same state file and a fresh evidence directory. The run fails at the upload step with `Image uploader upload failed`; it does not continue to note save or search. Start the uploader again before a normal smoke run.

To check isolation explicitly, use separate evidence directories and run the same API state twice:

```bash
mkdir -p "$evidence/first" "$evidence/second"
tool/e2e/run.sh "$api_state" "$evidence/first"
test ! -e .env
tool/e2e/run.sh "$api_state" "$evidence/second"
test ! -e .env
```

The API state must remain running between the two invocations. `run.sh` gives each invocation separate HOME/XDG storage, so SharedPreferences tokens cannot leak between runs. It preserves the caller's `CARGO_HOME` and `RUSTUP_HOME` so native Flutter assets can use the installed Rust toolchain; those directories are toolchain caches rather than app state. Shut down the API run with `e2e/down.sh` after both invocations.

## CI behavior

The repository's ordinary `flutter test integration_test/` invocation registers the smoke test as skipped unless `HAPPYNOTES_E2E_STATE` is set. This keeps the existing unit/widget CI job offline and unchanged. A live run is intentionally opt-in through `tool/e2e/run.sh`, which supplies the state, upload-capable credentials, API/uploader/image URLs, and evidence directory.

## Web Google sign-in touch smoke test

`google_signin_touch_test.py` routes a local release build through the
authorized production origin and verifies that WebKit and Chromium iPhone
profile taps, plus a desktop mouse click, open Google's sign-in popup. It does
not submit credentials. It requires Python, `uv` (or an environment with
Playwright 1.63.0), and installed WebKit/Chromium browser bundles.

Build with the exact Flutter version used by the web deployment, then run the
test with Playwright and its browsers installed:

```bash
bin/cf-build.sh production
uv run --with playwright==1.63.0 --no-project \
  python tool/e2e/google_signin_touch_test.py \
  --webkit-executable "$HOME/.cache/ms-playwright/webkit-2336/pw_run.sh" \
  --chromium-executable /usr/bin/google-chrome
```

When the matching Playwright browser bundle is installed, omit the two
`--*-executable` overrides. To compare Flutter versions, build each version
into a separate release directory and pass it with `--build-dir`.
