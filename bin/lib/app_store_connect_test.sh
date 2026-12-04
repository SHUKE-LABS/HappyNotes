#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=app_store_connect.sh
source "${ROOT}/bin/lib/app_store_connect.sh"

fixture="${ROOT}/bin/lib/testdata/build_uploads_itms_90683.json"
rendered="$(app_store_connect_render_build_upload_verdict "${fixture}" '2.10.1' '109')"

[[ "${rendered}" == *'- State: FAILED'* ]]
[[ "${rendered}" == *'- Error: ITMS-90683 — Missing purpose string in Info.plist; should contain a NSPhotoLibraryUsageDescription key.'* ]]
[[ "${rendered}" == *'- Warning: ITMS-90725 — SDK version issue.'* ]]

summary="$(mktemp)"
key_path="$(mktemp)"
mock_output="$(mktemp)"
trap 'rm -f "${summary}" "${key_path}" "${mock_output}"' EXIT

app_store_connect_render_build_upload_verdict \
    "${fixture}" '2.10.1' '109' "${summary}" > /dev/null
grep -F -- '- State: FAILED' "${summary}" > /dev/null
grep -F -- 'ITMS-90683' "${summary}" > /dev/null

openssl ecparam -name prime256v1 -genkey -noout -out "${key_path}"
jwt="$(app_store_connect_create_jwt 'TESTKEY123' '00000000-0000-0000-0000-000000000000' "${key_path}")"
IFS='.' read -r jwt_header jwt_payload jwt_signature <<< "${jwt}"
[[ -n "${jwt_header}" && -n "${jwt_payload}" && -n "${jwt_signature}" ]]
[[ "${jwt_signature}" != *'+'* && "${jwt_signature}" != *'/'* && "${jwt_signature}" != *'='* ]]
[[ "${#jwt_signature}" -eq 86 ]]
signature_bytes="$(JWT_SIGNATURE="${jwt_signature}" python3 -c '
import base64
import os

print(len(base64.urlsafe_b64decode(os.environ["JWT_SIGNATURE"] + "===")))
')"
[[ "${signature_bytes}" -eq 64 ]]

mock_calls=()
app_store_connect_api_get() {
    local path="$2"
    local output_path="$3"
    mock_calls+=("${path}")

    case "${path}" in
        /v1/apps\?*)
            printf '%s\n' '{"data":[{"id":"app-1"}]}' > "${output_path}"
            ;;
        /v1/apps/app-1/buildUploads\?*)
            cp "${fixture}" "${output_path}"
            ;;
        *)
            printf 'Unexpected App Store Connect path: %s\n' "${path}" >&2
            return 1
            ;;
    esac
}

app_store_connect_report_build_upload_verdict \
    'TESTKEY123' \
    '00000000-0000-0000-0000-000000000000' \
    "${key_path}" \
    'com.shukebeta.happynotes' \
    '2.10.1' \
    '109' \
    5 \
    1 > "${mock_output}"
mock_rendered="$(<"${mock_output}")"
[[ "${#mock_calls[@]}" -eq 2 ]]
[[ "${mock_calls[0]}" == /v1/apps\?* ]]
[[ "${mock_calls[1]}" == /v1/apps/app-1/buildUploads\?* ]]
[[ "${mock_calls[1]}" == *'filter%5BcfBundleShortVersionString%5D=2.10.1'* ]]
[[ "${mock_calls[1]}" == *'filter%5BcfBundleVersion%5D=109'* ]]
[[ "${mock_calls[1]}" == *'filter%5Bplatform%5D=IOS'* ]]
[[ "${mock_calls[1]}" == *'sort=-uploadedDate'* ]]
[[ "${mock_rendered}" == *'- State: FAILED'* ]]
[[ "${mock_rendered}" == *'ITMS-90683'* ]]

printf 'App Store Connect helper tests passed\n'
