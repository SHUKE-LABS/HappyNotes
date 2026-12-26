#!/usr/bin/env bash
# Shared by run.sh and run_ipad.sh. The sourcing script sets `profiles`, then
# calls listing_main with the name of its capture function.

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/../.." && pwd)"
evidence_dir="${LISTING_EVIDENCE_DIR:-$script_dir/out}"
env_file="$repo_root/.env"
capture_test=integration_test/listing_capture_test.dart
run_tmp_dir=""
photo_server_pid=""

die() {
  printf 'listing capture: %s\n' "$1" >&2
  exit 2
}

require_commands() {
  local command_name
  for command_name in "$@"; do
    command -v "$command_name" >/dev/null 2>&1 || \
      die "required command not found: $command_name"
  done
}

cleanup() {
  local status=$?
  trap - EXIT INT TERM
  [[ -z "$photo_server_pid" ]] || kill "$photo_server_pid" 2>/dev/null || true
  rm -f -- "$env_file"
  rm -rf -- "$run_tmp_dir"
  exit "$status"
}

# The app must not see the operator's own settings, but the build needs its caches.
use_temporary_home() {
  export PUB_CACHE="${PUB_CACHE:-$HOME/.pub-cache}"
  export CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}"
  export RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}"
  PYTHONUSERBASE="${PYTHONUSERBASE:-$(python3 -c 'import site; print(site.getuserbase())')}"
  export PYTHONUSERBASE
  export HOME="$run_tmp_dir/home"
  export XDG_DATA_HOME="$run_tmp_dir/xdg-data"
  export XDG_CONFIG_HOME="$run_tmp_dir/xdg-config"
  export XDG_CACHE_HOME="$run_tmp_dir/xdg-cache"
  mkdir -p -- "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
}

# The notes point at the photos on this machine, so nothing is uploaded.
start_photo_server() {
  local port
  port="$(python3 -c 'import socket
s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
  python3 -m http.server "$port" --bind 127.0.0.1 \
    --directory "$script_dir/assets/photos" >"$evidence_dir/photo-server.log" 2>&1 &
  photo_server_pid=$!
  photo_base_url="http://127.0.0.1:$port"
  curl --silent --fail --retry 10 --retry-connrefused --retry-delay 1 \
    --output /dev/null "$photo_base_url/surf.jpg" || die 'the photo server did not start'
}

# ENV_NAME=production only hides the "[STAGING]" suffix of the home page title.
write_app_env() {
  cat >"$env_file" <<EOF
API_BASE_URL=$api_base_url
IMG_BASE_URL=${LISTING_IMG_BASE_URL:-https://staging-happynotes-img.dev.shukebeta.com}
UPLOADER_BASE_URL=${LISTING_UPLOADER_BASE_URL:-https://staging-happynotes-img-uploader.dev.shukebeta.com}
PRIVATE_NOTE_ONLY=1
MARKDOWN_IS_ENABLED=1
ENV_NAME=production
EOF
}

# What the capture test needs, as one JSON value: the seed of a language, the
# scenes of captions.json and the sizes of this runner's profiles.
capture_plan() {
  jq -cn \
    --slurpfile seed "$evidence_dir/seed-$1.json" \
    --slurpfile captions "$script_dir/captions.json" \
    --slurpfile settings "$script_dir/profiles.json" \
    '$seed[0] + {
      scenes: ($captions[0][$seed[0].language] | keys),
      profiles: ($settings[0].profiles | with_entries(select(.key | IN($ARGS.positional[]))))
    }' --args "${profiles[@]}"
}

show_failure() {
  grep -En 'EXCEPTION|TestFailure|Timed out|Failing tests|Error:' "$1" | sed -E \
    -e 's/(password: )[[:alnum:]!@#$%^&*._-]+/\1[redacted]/g' \
    -e 's/("token"[[:space:]]*:[[:space:]]*")[^"]+/\1[redacted]/g' \
    -e 's/(token: )[[:alnum:]._-]+/\1[redacted]/g' | tail -n 40 >&2
}

# $1 is a function that runs the test for one language: it gets the capture
# plan and the raw directory, and writes to stdout.
listing_main() {
  local capture="$1" language log raw_dir
  shift
  require_commands python3
  python3 -c 'import PIL' >/dev/null 2>&1 || \
    die 'Pillow is required; install it with python3 -m pip install Pillow'

  if [[ "${1:-}" != --compose-only ]]; then
    require_commands curl flutter jq
    [[ -n "${LISTING_USERNAME:-}" ]] || die 'LISTING_USERNAME is required'
    [[ -n "${LISTING_PASSWORD:-}" ]] || die 'LISTING_PASSWORD is required'
    export LISTING_PASSWORD
    [[ ! -e "$env_file" && ! -L "$env_file" ]] || \
      die "refusing to overwrite $env_file; use a dedicated checkout without .env"
    api_base_url="${LISTING_API_BASE_URL:-https://staging-happynotes-api.dev.shukebeta.com}"
    mkdir -p -- "$evidence_dir"
    evidence_dir="$(cd -- "$evidence_dir" && pwd)"
    run_tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/happynotes-listing-XXXXXX")"
    trap cleanup EXIT INT TERM

    use_temporary_home
    start_photo_server
    python3 "$script_dir/seed_capture_account.py" --api "$api_base_url" \
      --username "$LISTING_USERNAME" --photo-base-url "$photo_base_url" \
      --output-dir "$evidence_dir"
    write_app_env

    cd -- "$repo_root"
    for language in en zh; do
      raw_dir="$evidence_dir/raw/$language"
      log="$evidence_dir/runner-${profiles[0]}-$language.log"
      mkdir -p -- "$raw_dir"
      printf 'listing capture: rendering %s in %s\n' "${profiles[*]}" "$language"
      if ! "$capture" "$(capture_plan "$language")" "$raw_dir" >"$log" 2>&1; then
        show_failure "$log"
        die "the $language capture failed; see $log"
      fi
    done
  fi

  python3 "$script_dir/compose_screenshots.py" --root "$evidence_dir" "${profiles[@]}"
  python3 "$script_dir/validate_screenshots.py" --root "$evidence_dir" "${profiles[@]}"
  printf 'listing capture: evidence=%s\n' "$evidence_dir"
}
