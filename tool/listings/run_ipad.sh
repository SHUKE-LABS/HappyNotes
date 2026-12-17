#!/usr/bin/env bash

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "${script_dir}/../.." && pwd)"
evidence_dir="${LISTING_EVIDENCE_DIR:-${script_dir}/out}"
raw_dir="$evidence_dir/raw-ipad"
output_dir="${LISTING_IPAD_OUTPUT_DIR:-$repo_root/listings/screenshots}"
env_file="$repo_root/.env"
simulator_name="${LISTING_IPAD_SIMULATOR_NAME:-iPad Pro 13-inch (M5)}"
simulator_udid="${LISTING_IPAD_SIMULATOR_UDID:-}"

die() {
  printf 'listing iPad capture: %s\n' "$1" >&2
  exit 2
}

for command_name in curl flutter jq python3 xcrun mktemp grep; do
  command -v "$command_name" >/dev/null 2>&1 || \
    die "required command not found: $command_name"
done

python3 -c 'import PIL' >/dev/null 2>&1 || \
  die 'Pillow is required; install it with python3 -m pip install Pillow'
original_python_user_base="${PYTHONUSERBASE:-$(python3 -c 'import site; print(site.getuserbase())')}"

if ! command -v rustc >/dev/null 2>&1; then
  command -v rustup >/dev/null 2>&1 || die 'required command not found: rustup'
fi

[[ -n "${LISTING_USERNAME:-}" ]] || die 'LISTING_USERNAME is required'
[[ -n "${LISTING_PASSWORD:-}" ]] || die 'LISTING_PASSWORD is required'
[[ ! -e "$env_file" && ! -L "$env_file" ]] || \
  die "refusing to overwrite $env_file; use a dedicated checkout without .env"

if [[ -z "$simulator_udid" ]]; then
  simulator_udid="$(
    xcrun simctl list devices available --json |
      jq -er --arg name "$simulator_name" \
        '[.devices[][] | select(.name == $name)][0].udid // empty'
  )" || die "iPad simulator not found: $simulator_name"
fi
[[ -n "$simulator_udid" ]] || die "iPad simulator not found: $simulator_name"

mkdir -p -- "$raw_dir" "$output_dir"
original_pub_cache="${PUB_CACHE:-${HOME:-}/.pub-cache}"
original_cargo_home="${CARGO_HOME:-${HOME:-}/.cargo}"
original_rustup_home="${RUSTUP_HOME:-${HOME:-}/.rustup}"
run_tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/happynotes-listing-ipad-XXXXXX")"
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
# The macmini may keep rustup's toolchains installed without exposing their
# bin directory in its login PATH. Native iOS hooks need rustc on PATH when
# cargo builds super_native_extensions. An existing rustc is respected;
# otherwise LISTING_RUST_TOOLCHAIN selects the rustup toolchain.
if ! command -v rustc >/dev/null 2>&1; then
  rust_toolchain="${LISTING_RUST_TOOLCHAIN:-1.97.1}"
  native_rust_bin="$(rustup run "$rust_toolchain" rustc --print sysroot)/bin"
  export PATH="$native_rust_bin:$PATH"
fi

LISTING_EVIDENCE_DIR="$evidence_dir" \
  "$script_dir/seed_capture_account.sh"

capture_date="$(jq -er '.captureDate' "$evidence_dir/seed.json")"
api_base_url="${LISTING_API_BASE_URL:-https://staging-happynotes-api.dev.shukebeta.com}"
img_base_url="${LISTING_IMG_BASE_URL:-https://staging-happynotes-img.dev.shukebeta.com}"
uploader_base_url="${LISTING_UPLOADER_BASE_URL:-https://staging-happynotes-img-uploader.dev.shukebeta.com}"
capture_define_file="$run_tmp_dir/listing-capture.env"

cat >"$env_file" <<EOF
API_BASE_URL=$api_base_url
IMG_BASE_URL=$img_base_url
UPLOADER_BASE_URL=$uploader_base_url
PRIVATE_NOTE_ONLY=1
MARKDOWN_IS_ENABLED=1
ENV_NAME=staging
EOF

export LISTING_CAPTURE_DATE="$capture_date"
export LISTING_CAPTURE_PROFILE="ipad-13"
export LISTING_CAPTURE_EVIDENCE_DIR="$raw_dir"
cat >"$capture_define_file" <<EOF
LISTING_USERNAME=$LISTING_USERNAME
LISTING_PASSWORD=$LISTING_PASSWORD
LISTING_CAPTURE_DATE=$capture_date
LISTING_CAPTURE_PROFILE=ipad-13
LISTING_CAPTURE_EVIDENCE_DIR=$raw_dir
LISTING_CAPTURE_USE_DRIVER=true
EOF

device_state="$(
  xcrun simctl list devices --json |
    jq -er --arg udid "$simulator_udid" \
      '.devices[][] | select(.udid == $udid) | .state'
)" || die "iPad simulator UDID is not available: $simulator_udid"
if [[ "$device_state" != "Booted" ]]; then
  xcrun simctl boot "$simulator_udid"
fi
xcrun simctl bootstatus "$simulator_udid" -b

printf 'listing iPad capture: rendering 2064x2752 app-body scenes on %s\n' \
  "$simulator_name"
runner_log="$evidence_dir/ipad-runner.log"
set +e
flutter drive \
  --driver=test_driver/listing_capture.dart \
  --target=integration_test/listing_capture_test.dart \
  -d "$simulator_udid" \
  --dart-define-from-file="$capture_define_file" \
  >"$runner_log" 2>&1
status=$?
set -e
if ((status != 0)); then
  grep -En 'EXCEPTION|TestFailure|Failing tests|Error:' "$runner_log" | sed -E \
    -e 's/(password: )[[:alnum:]!@#$%^&*._-]+/\1[redacted]/g' \
    -e 's/("token"[[:space:]]*:[[:space:]]*")[^"]+/\1[redacted]/g' \
    -e 's/(token: )[[:alnum:]._-]+/\1[redacted]/g' | tail -n 40 >&2
  exit "$status"
fi

for scene in day-view note-editor tags search; do
  cp -- "$raw_dir/ipad-13-${scene}.png" \
    "$output_dir/ipad-13-${scene}.png"
done

python3 "$script_dir/validate_screenshots.py" \
  --profile ipad-13 \
  --input-dir "$output_dir"

printf 'listing iPad capture: evidence=%s\n' "$evidence_dir"
