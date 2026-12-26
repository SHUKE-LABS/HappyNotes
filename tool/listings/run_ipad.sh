#!/usr/bin/env bash
# Captures the 13-inch iPad set on a macOS host with a Simulator. See README.md.

source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

profiles=(ipad-13)
simulator_name="${LISTING_IPAD_SIMULATOR_NAME:-iPad Pro 13-inch (M5)}"
simulator_udid="${LISTING_IPAD_SIMULATOR_UDID:-}"

boot_simulator() {
  local state
  if [[ -z "$simulator_udid" ]]; then
    simulator_udid="$(xcrun simctl list devices available --json |
      jq -er --arg name "$simulator_name" \
        '[.devices[][] | select(.name == $name)][0].udid // empty')" || \
      die "iPad simulator not found: $simulator_name"
  fi
  state="$(xcrun simctl list devices --json |
    jq -er --arg udid "$simulator_udid" \
      '.devices[][] | select(.udid == $udid) | .state')" || \
    die "iPad simulator UDID is not available: $simulator_udid"
  [[ "$state" == Booted ]] || xcrun simctl boot "$simulator_udid"
  xcrun simctl bootstatus "$simulator_udid" -b
}

# cargo needs rustc on PATH to build super_native_extensions. rustup can have a
# toolchain that is not on PATH.
find_rust() {
  local sysroot
  command -v rustc >/dev/null 2>&1 && return
  require_commands rustup
  sysroot="$(rustup run "${LISTING_RUST_TOOLCHAIN:-1.99.0}" rustc --print sysroot)"
  export PATH="$sysroot/bin:$PATH"
}

# An app in the Simulator gets no environment from here, but it can write to
# the disk of the host.
capture_on_ipad() {
  local defines="$run_tmp_dir/defines.json"
  (umask 077 && jq -n --arg plan "$1" --arg evidence "$2" '{
    LISTING_CAPTURE_PLAN: $plan,
    LISTING_CAPTURE_EVIDENCE_DIR: $evidence,
    LISTING_PASSWORD: env.LISTING_PASSWORD
  }' >"$defines")
  flutter test "$capture_test" -d "$simulator_udid" --dart-define-from-file="$defines"
}

if [[ "${1:-}" != --compose-only ]]; then
  require_commands jq xcrun
  find_rust
  boot_simulator
fi
listing_main capture_on_ipad "$@"
