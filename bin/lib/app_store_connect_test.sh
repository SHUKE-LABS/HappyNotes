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
trap 'rm -f "${summary}" "${key_path}"' EXIT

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

printf 'App Store Connect helper tests passed\n'
