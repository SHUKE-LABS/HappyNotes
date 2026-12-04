# Helpers for reading App Store Connect build-upload verdicts.


app_store_connect_base64url() {
    base64 | tr -d '\r\n' | tr '+/' '-_' | tr -d '='
}


app_store_connect_create_jwt() {
    local key_id="${1:?App Store Connect key ID is required}"
    local issuer_id="${2:?App Store Connect issuer ID is required}"
    local key_path="${3:?App Store Connect key path is required}"
    local issued_at="" expires_at="" header="" payload="" signing_input="" signature=""

    [[ -r "${key_path}" ]] || {
        printf 'App Store Connect key is not readable: %s\n' "${key_path}" >&2
        return 1
    }

    issued_at="$(date +%s)"
    expires_at=$((issued_at + 900))
    header="$(jq -cn --arg kid "${key_id}" '{alg: "ES256", kid: $kid, typ: "JWT"}' \
        | app_store_connect_base64url)"
    payload="$(jq -cn \
        --arg iss "${issuer_id}" \
        --argjson iat "${issued_at}" \
        --argjson exp "${expires_at}" \
        '{iss: $iss, iat: $iat, exp: $exp, aud: "appstoreconnect-v1"}' \
        | app_store_connect_base64url)"
    signing_input="${header}.${payload}"

    # openssl emits an ASN.1/DER ECDSA signature; JWS requires the fixed-width
    # raw R || S form instead. The runner's Python 3 is used only as a small
    # standard-library DER decoder, so no third-party JWT package is needed.
    if ! signature="$(printf '%s' "${signing_input}" \
        | openssl dgst -sha256 -sign "${key_path}" \
        | python3 -c '
import base64
import sys


def read_tlv(blob, offset, expected_tag):
    if offset + 2 > len(blob) or blob[offset] != expected_tag:
        raise ValueError("unexpected DER tag")

    length_byte = blob[offset + 1]
    offset += 2
    if length_byte & 0x80:
        length_size = length_byte & 0x7f
        if length_size == 0 or length_size > 4 or offset + length_size > len(blob):
            raise ValueError("invalid DER length")
        length = int.from_bytes(blob[offset:offset + length_size], "big")
        offset += length_size
    else:
        length = length_byte

    end = offset + length
    if end > len(blob):
        raise ValueError("truncated DER value")
    return blob[offset:end], end


der = sys.stdin.buffer.read()
sequence, sequence_end = read_tlv(der, 0, 0x30)
if sequence_end != len(der):
    raise ValueError("trailing DER data")
r, offset = read_tlv(sequence, 0, 0x02)
s, offset = read_tlv(sequence, offset, 0x02)
if offset != len(sequence):
    raise ValueError("trailing ECDSA values")

r = r.lstrip(b"\x00")
s = s.lstrip(b"\x00")
if not r or not s or len(r) > 32 or len(s) > 32:
    raise ValueError("ECDSA value is not a P-256 integer")

raw_signature = r.rjust(32, b"\x00") + s.rjust(32, b"\x00")
sys.stdout.write(base64.urlsafe_b64encode(raw_signature).rstrip(b"=").decode("ascii"))
')"; then
        printf 'Unable to create an App Store Connect ES256 signature\n' >&2
        return 1
    fi

    printf '%s.%s.%s\n' "${header}" "${payload}" "${signature}"
}


app_store_connect_api_get() {
    local token="${1:?Bearer token is required}"
    local path="${2:?API path is required}"
    local output_path="${3:?API output path is required}"
    local headers_path="" status=""

    headers_path="$(mktemp)"
    printf 'Authorization: Bearer %s\nAccept: application/json\n' "${token}" > "${headers_path}"

    if ! status="$(curl \
        --silent \
        --show-error \
        --output "${output_path}" \
        --write-out '%{http_code}' \
        --header "@${headers_path}" \
        "https://api.appstoreconnect.apple.com${path}")"; then
        rm -f "${headers_path}"
        printf 'App Store Connect API request failed: %s\n' "${path}" >&2
        return 1
    fi
    rm -f "${headers_path}"

    if [[ "${status}" != 2* ]]; then
        printf 'App Store Connect API request returned HTTP %s: %s\n' "${status}" "${path}" >&2
        return 1
    fi
}


app_store_connect_emit_verdict() {
    local summary_path="${1:-}"

    if [[ -n "${summary_path}" ]]; then
        tee -a "${summary_path}"
    else
        cat
    fi
}


app_store_connect_render_build_upload_verdict() {
    local json_path="${1:?buildUploads JSON path is required}"
    local expected_version="${2:?build version is required}"
    local expected_build="${3:?build number is required}"
    local summary_path="${4:-}"
    local selected="" state="" error_lines="" warning_lines=""

    if ! selected="$(jq -c \
        --arg version "${expected_version}" \
        --arg build "${expected_build}" \
        '[.data[]? | select(
            (.attributes.cfBundleShortVersionString // "") == $version
            and ((.attributes.cfBundleVersion // "") | tostring) == $build
        )] | .[0] // empty' "${json_path}")"; then
        printf 'Unable to parse App Store Connect buildUploads response\n' >&2
        return 1
    fi
    [[ -n "${selected}" ]] || {
        printf 'No matching App Store Connect build upload for %s (%s)\n' \
            "${expected_version}" "${expected_build}" >&2
        return 1
    }

    state="$(jq -r '.attributes.state.state // "UNKNOWN"' <<<"${selected}")"
    error_lines="$(jq -r '
        .attributes.state.errors[]?
        | "- Error: \(.code // "unknown") — \((.description // "no description") | gsub("[\r\n]+"; " "))"
    ' <<<"${selected}")"
    warning_lines="$(jq -r '
        .attributes.state.warnings[]?
        | "- Warning: \(.code // "unknown") — \((.description // "no description") | gsub("[\r\n]+"; " "))"
    ' <<<"${selected}")"

    {
        printf '## App Store Connect buildUploads verdict\n'
        printf -- '- Build: %s (%s)\n' "${expected_version}" "${expected_build}"
        printf -- '- State: %s\n' "${state}"
        if [[ -n "${error_lines}" ]]; then
            printf '%s\n' "${error_lines}"
        else
            printf '%s\n' '- Errors: none'
        fi
        if [[ -n "${warning_lines}" ]]; then
            printf '%s\n' "${warning_lines}"
        else
            printf '%s\n' '- Warnings: none'
        fi
    } | app_store_connect_emit_verdict "${summary_path}"
}


app_store_connect_report_build_upload_verdict() {
    local key_id="${1:?App Store Connect key ID is required}"
    local issuer_id="${2:?App Store Connect issuer ID is required}"
    local key_path="${3:?App Store Connect key path is required}"
    local bundle_id="${4:?App bundle ID is required}"
    local expected_version="${5:?build version is required}"
    local expected_build="${6:?build number is required}"
    local max_wait_seconds="${7:-600}"
    local poll_interval_seconds="${8:-30}"
    local summary_path="${9:-}"
    local temp_dir="" token="" encoded_bundle_id="" encoded_version="" encoded_build=""
    local app_response="" app_id="" uploads_path="" uploads_response=""
    local found_count=0 state="" deadline=0 no_record_deadline=0
    local no_record_wait_seconds=60 render_status=0

    [[ "${max_wait_seconds}" =~ ^[0-9]+$ && "${max_wait_seconds}" -gt 0 ]] || {
        printf 'Invalid App Store Connect maximum wait: %s\n' "${max_wait_seconds}" >&2
        return 1
    }
    [[ "${poll_interval_seconds}" =~ ^[0-9]+$ && "${poll_interval_seconds}" -gt 0 ]] || {
        printf 'Invalid App Store Connect poll interval: %s\n' "${poll_interval_seconds}" >&2
        return 1
    }

    temp_dir="$(mktemp -d)"
    if ! token="$(app_store_connect_create_jwt "${key_id}" "${issuer_id}" "${key_path}")"; then
        rm -rf "${temp_dir}"
        return 1
    fi
    if ! encoded_bundle_id="$(printf '%s' "${bundle_id}" | jq -sRr @uri)" \
        || ! encoded_version="$(printf '%s' "${expected_version}" | jq -sRr @uri)" \
        || ! encoded_build="$(printf '%s' "${expected_build}" | jq -sRr @uri)"; then
        printf 'Unable to URL-encode App Store Connect build filters\n' >&2
        rm -rf "${temp_dir}"
        return 1
    fi

    app_response="${temp_dir}/apps.json"
    if ! app_store_connect_api_get "${token}" \
        "/v1/apps?filter%5BbundleId%5D=${encoded_bundle_id}&limit=2" \
        "${app_response}"; then
        rm -rf "${temp_dir}"
        return 1
    fi
    if ! app_id="$(jq -er '.data // [] | if length == 1 then .[0].id else empty end' "${app_response}")"; then
        printf 'No unique App Store Connect app found for bundle ID %s\n' "${bundle_id}" >&2
        rm -rf "${temp_dir}"
        return 1
    fi

    uploads_path="/v1/apps/${app_id}/buildUploads?filter%5BcfBundleShortVersionString%5D=${encoded_version}&filter%5BcfBundleVersion%5D=${encoded_build}&filter%5Bplatform%5D=IOS&sort=-uploadedDate&limit=50"
    uploads_response="${temp_dir}/build-uploads.json"
    deadline=$((SECONDS + max_wait_seconds))
    if (( no_record_wait_seconds > max_wait_seconds )); then
        no_record_wait_seconds="${max_wait_seconds}"
    fi
    no_record_deadline=$((SECONDS + no_record_wait_seconds))

    while (( SECONDS <= deadline )); do
        if ! app_store_connect_api_get "${token}" "${uploads_path}" "${uploads_response}"; then
            rm -rf "${temp_dir}"
            return 1
        fi
        if ! found_count="$(jq -r \
            --arg version "${expected_version}" \
            --arg build "${expected_build}" \
            '[.data[]? | select(
                (.attributes.cfBundleShortVersionString // "") == $version
                and ((.attributes.cfBundleVersion // "") | tostring) == $build
            )] | length' "${uploads_response}")"; then
            printf 'Unable to parse App Store Connect buildUploads response\n' >&2
            rm -rf "${temp_dir}"
            return 1
        fi

        if (( found_count > 0 )); then
            state="$(jq -r \
                --arg version "${expected_version}" \
                --arg build "${expected_build}" \
                '[.data[]? | select(
                    (.attributes.cfBundleShortVersionString // "") == $version
                    and ((.attributes.cfBundleVersion // "") | tostring) == $build
                )][0].attributes.state.state // "UNKNOWN"' "${uploads_response}")"
            case "${state}" in
                FAILED|COMPLETE)
                    if app_store_connect_render_build_upload_verdict \
                        "${uploads_response}" "${expected_version}" "${expected_build}" "${summary_path}"; then
                        render_status=0
                    else
                        render_status=$?
                    fi
                    rm -rf "${temp_dir}"
                    return "${render_status}"
                    ;;
                *)
                    printf 'App Store Connect buildUploads state: %s; waiting for FAILED or COMPLETE\n' \
                        "${state}"
                    ;;
            esac
        elif (( SECONDS >= no_record_deadline )); then
            printf 'No App Store Connect buildUploads record for %s (%s) after %s seconds; stopping\n' \
                "${expected_version}" "${expected_build}" "${no_record_wait_seconds}" >&2
            rm -rf "${temp_dir}"
            return 1
        fi

        if (( SECONDS >= deadline )); then
            break
        fi
        sleep "${poll_interval_seconds}"
    done

    if (( found_count > 0 )); then
        printf 'App Store Connect buildUploads did not reach a terminal state within %s seconds\n' \
            "${max_wait_seconds}" >&2
        if app_store_connect_render_build_upload_verdict \
            "${uploads_response}" "${expected_version}" "${expected_build}" "${summary_path}"; then
            render_status=0
        else
            render_status=$?
        fi
    else
        printf 'No App Store Connect buildUploads record for %s (%s)\n' \
            "${expected_version}" "${expected_build}" >&2
        render_status=1
    fi
    rm -rf "${temp_dir}"
    return "${render_status:-1}"
}
