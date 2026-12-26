#!/usr/bin/env bash
# Captures the iPhone 6.9-inch and Play phone sets on Linux. See README.md.

source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

profiles=(iphone-6.9 play-phone)

# A desktop app keeps its settings in HOME: it must not touch those of the
# operator. The build still needs its caches.
capture_on_linux() (
  export PUB_CACHE="${PUB_CACHE:-$HOME/.pub-cache}"
  export CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}"
  export RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}"
  export HOME="$run_tmp_dir/home"
  export XDG_DATA_HOME="$HOME/data" XDG_CONFIG_HOME="$HOME/config" XDG_CACHE_HOME="$HOME/cache"
  mkdir -p -- "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  LISTING_CAPTURE_PLAN="$1" LISTING_CAPTURE_EVIDENCE_DIR="$2" \
    xvfb-run -a -s '-screen 0 1320x2868x24' \
    flutter test "$capture_test" -d linux
)

[[ "${1:-}" == --compose-only ]] || require_commands xvfb-run
listing_main capture_on_linux "$@"
