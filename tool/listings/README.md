# iOS listing capture

This opt-in workflow seeds a dedicated staging account with fictional notes,
drives the real Flutter UI on a Linux host, and writes the three 6.9-inch
listing PNGs. It never runs as part of the ordinary Flutter test suite or CI.

The account variables are supplied by the operator and are never written to
the repository:

```bash
export LISTING_USERNAME='dedicated-capture-account'
export LISTING_EMAIL='dedicated-capture-account@example.invalid'
export LISTING_PASSWORD='use-the-account-password'
export LISTING_EVIDENCE_DIR="$(mktemp -d)"
tool/listings/run.sh
```

`seed_capture_account.sh` is idempotent for this ticket: it deletes all notes
from the dedicated capture account before creating six fictional notes on one
Pacific/Auckland capture date. Use this script only with that disposable
staging account. It writes only note IDs, tags, the date, and the Markdown
note ID to `seed.json`.

The capture test sets a 440x897 logical app-body viewport and renders it at 3x,
so the Flutter `RepaintBoundary` produces 1320x2691 body pixels. Linux has no
iOS system status bar; `compose_status_bar.py` creates the 1320x2868 final
canvas, copies only the 177-pixel status-bar strip from the previous verified
6.9-inch capture, then places the untouched Flutter body below it. This
composition is not a substitute for the deferred search capture tracked in
[HappyNotes.Api#208](https://github.com/SHUKE-LABS/HappyNotes.Api/issues/208).

The runner refuses to overwrite an existing `.env`; use a clean dedicated
checkout for the capture. Generated evidence belongs under
`tool/listings/out/` and is ignored by git.
