#!/usr/bin/env bash

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "${script_dir}/../.." && pwd)"
evidence_dir="${LISTING_EVIDENCE_DIR:-${script_dir}/out}"
raw_dir="$evidence_dir/raw"
env_file="$repo_root/.env"

die() {
  printf 'listing capture: %s\n' "$1" >&2
  exit 2
}

for command_name in curl flutter jq python3 rg xvfb-run; do
  command -v "$command_name" >/dev/null 2>&1 || \
    die "required command not found: $command_name"
done

python3 -c 'import PIL' >/dev/null 2>&1 || \
  die 'Pillow is required; install it with python3 -m pip install Pillow'
original_python_user_base="${PYTHONUSERBASE:-$(python3 -c 'import site; print(site.getuserbase())')}"

[[ -n "${LISTING_USERNAME:-}" ]] || die 'LISTING_USERNAME is required'
[[ -n "${LISTING_PASSWORD:-}" ]] || die 'LISTING_PASSWORD is required'
[[ ! -e "$env_file" && ! -L "$env_file" ]] || \
  die "refusing to overwrite $env_file; use a dedicated checkout without .env"

mkdir -p -- "$raw_dir"
original_pub_cache="${PUB_CACHE:-${HOME:-}/.pub-cache}"
original_cargo_home="${CARGO_HOME:-${HOME:-}/.cargo}"
original_rustup_home="${RUSTUP_HOME:-${HOME:-}/.rustup}"
run_tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/happynotes-listing-XXXXXX")"
mkdir -p -- "$run_tmp_dir/home" "$run_tmp_dir/xdg-data" \
  "$run_tmp_dir/xdg-config" "$run_tmp_dir/xdg-cache"
cleanup() {
  local status=$?
  trap - EXIT INT TERM
  rm -f -- "$env_file"
  rm -rf -- "$run_tmp_dir"
  exit "$status"
}
trap cleanup EXIT INT TERM

export HOME="$run_tmp_dir/home"
export XDG_DATA_HOME="$run_tmp_dir/xdg-data"
export XDG_CONFIG_HOME="$run_tmp_dir/xdg-config"
export XDG_CACHE_HOME="$run_tmp_dir/xdg-cache"
export PUB_CACHE="$original_pub_cache"
export CARGO_HOME="$original_cargo_home"
export RUSTUP_HOME="$original_rustup_home"
export PYTHONUSERBASE="$original_python_user_base"

LISTING_EVIDENCE_DIR="$evidence_dir" \
  "$script_dir/seed_capture_account.sh"

capture_date="$(jq -er '.captureDate' "$evidence_dir/seed.json")"
api_base_url="${LISTING_API_BASE_URL:-https://staging-happynotes-api.dev.shukebeta.com}"
img_base_url="${LISTING_IMG_BASE_URL:-https://staging-happynotes-img.dev.shukebeta.com}"
uploader_base_url="${LISTING_UPLOADER_BASE_URL:-https://staging-happynotes-img-uploader.dev.shukebeta.com}"

cat >"$env_file" <<EOF
API_BASE_URL=$api_base_url
IMG_BASE_URL=$img_base_url
UPLOADER_BASE_URL=$uploader_base_url
PRIVATE_NOTE_ONLY=1
MARKDOWN_IS_ENABLED=1
ENV_NAME=staging
EOF

export LISTING_CAPTURE_DATE="$capture_date"
export LISTING_CAPTURE_PROFILE="iphone-6.9"
export LISTING_CAPTURE_EVIDENCE_DIR="$raw_dir"

printf 'listing capture: rendering real Flutter screens for %s\n' "$capture_date"
runner_log="$evidence_dir/runner.log"
set +e
xvfb-run -a -s '-screen 0 1320x2868x24' \
  flutter test integration_test/listing_capture_test.dart -d linux \
  >"$runner_log" 2>&1
status=$?
set -e
if ((status != 0)); then
  rg -n 'EXCEPTION|TestFailure|Failing tests|Error:' "$runner_log" | sed -E \
    -e 's/(password: )[[:alnum:]!@#$%^&*._-]+/\1[redacted]/g' \
    -e 's/("token"[[:space:]]*:[[:space:]]*")[^"]+/\1[redacted]/g' \
    -e 's/(token: )[[:alnum:]._-]+/\1[redacted]/g' | tail -n 40 >&2
  exit "$status"
fi

python3 "$script_dir/compose_status_bar.py" \
  --status-bar-source "$script_dir/assets/iphone-6.9-status-bar.png" \
  --input-dir "$raw_dir" \
  --output-dir "$repo_root/listings/screenshots"

python3 "$script_dir/validate_screenshots.py" \
  --profile iphone-6.9 \
  --input-dir "$repo_root/listings/screenshots"

printf 'listing capture: evidence=%s\n' "$evidence_dir"
