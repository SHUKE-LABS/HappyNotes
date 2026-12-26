#!/usr/bin/env bash
# Captures the iPhone 6.9-inch and Play phone sets on Linux. See README.md.

source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

profiles=(iphone-6.9 play-phone)

capture_on_linux() {
  LISTING_CAPTURE_PLAN="$1" LISTING_CAPTURE_EVIDENCE_DIR="$2" \
    xvfb-run -a -s '-screen 0 1320x2868x24' \
    flutter test "$capture_test" -d linux
}

[[ "${1:-}" == --compose-only ]] || require_commands xvfb-run
listing_main capture_on_linux "$@"
