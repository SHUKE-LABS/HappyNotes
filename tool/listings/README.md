# iOS listing capture

This opt-in workflow seeds a dedicated staging account with fictional notes,
drives the real Flutter UI, and writes four-scene iPhone 6.9-inch and 13-inch
iPad listing PNGs. It never runs as part of the ordinary Flutter test suite or
CI.

The account variables are supplied by the operator and are never written to
the repository:

```bash
export LISTING_USERNAME='dedicated-capture-account'
export LISTING_EMAIL='dedicated-capture-account@example.invalid'
export LISTING_PASSWORD='use-the-account-password'
export LISTING_EVIDENCE_DIR="$(mktemp -d)"
tool/listings/run.sh
```

Run `tool/listings/run.sh` on Linux for the iPhone set. Run
`tool/listings/run_ipad.sh` on the macmini Simulator host for the iPad set;
it selects `iPad Pro 13-inch (M5)` by default, or accepts
`LISTING_IPAD_SIMULATOR_NAME`/`LISTING_IPAD_SIMULATOR_UDID`.

Both runners require Pillow in the `python3` environment used for the capture.
Install it before running either script:

```bash
python3 -m pip install Pillow
```

The runners check the import before seeding or building and preserve Python's
user-site location while using a temporary `HOME`.

`seed_capture_account.sh` is idempotent for this ticket: it deletes all notes
from the dedicated capture account before creating six fictional notes on one
Pacific/Auckland capture date. Use this script only with that disposable
staging account. It writes only note IDs, tags, the date, and the Markdown
note ID to `seed.json`.

The iPhone profile sets a 440x897 logical app-body viewport and renders it at
3x, so the Flutter `RepaintBoundary` produces 1320x2691 body pixels. Linux has
no iOS system status bar; `compose_status_bar.py` creates the 1320x2868 final
canvas from the committed clean `assets/iphone-6.9-status-bar.png` strip and
the untouched Flutter body. The iPad profile renders a 1032x1376 logical
app-body viewport at 2x, producing direct 2064x2752 PNGs without reusing the
iPhone status-bar strip. The macOS runner uses the official integration-test
screenshot driver to return each native simulator capture to the host; it does
not compose the iPhone strip onto iPad images.

The iPad runner uses `rustc` from `PATH` when available. Otherwise it uses
the `1.99.0` rustup toolchain, or the toolchain named by
`LISTING_RUST_TOOLCHAIN`. The iPad runner passes the disposable
`LISTING_PASSWORD` through `--dart-define-from-file`; Flutter writes that
define into ignored build settings, so rotate the staging account if the
capture host is shared.

Both profiles capture day view, Markdown editor, tags, and a search result
from the seeded account. Validate the committed set with:

```bash
python3 tool/listings/validate_screenshots.py \
  --input-dir listings/screenshots
```

The validator prints each PNG header size and its `(0,0)` pixel beside the
background at `(8,8)`, requires the complete 8x8 corner to be uniform, and
requires exactly eight final files.

The runner refuses to overwrite an existing `.env`; use a clean dedicated
checkout for the capture. Generated evidence belongs under
`tool/listings/out/` and is ignored by git.
