#!/usr/bin/env bash

set -Eeuo pipefail

api_base_url="${LISTING_API_BASE_URL:-https://staging-happynotes-api.dev.shukebeta.com}"
username="${LISTING_USERNAME:?LISTING_USERNAME must name the dedicated capture account}"
password="${LISTING_PASSWORD:?LISTING_PASSWORD must be supplied outside the repository}"
email="${LISTING_EMAIL:-${username}@example.invalid}"
capture_date="${LISTING_CAPTURE_DATE:-$(TZ=Pacific/Auckland date +%F)}"
timezone="${LISTING_TIMEZONE:-Pacific/Auckland}"
evidence_dir="${LISTING_EVIDENCE_DIR:-tool/listings/out}"
marker="listing-227"

mkdir -p -- "$evidence_dir"

json_request() {
  local method="$1"
  local url="$2"
  local data="$3"
  shift 3
  curl --silent --show-error --fail --retry 2 --connect-timeout 10 \
    --max-time 30 -X "$method" "$url" \
    -H 'Content-Type: application/json' "$@" --data "$data"
}

registration_payload="$(jq -cn \
  --arg username "$username" \
  --arg email "$email" \
  --arg password "$password" \
  '{username: $username, email: $email, password: $password}')"

# Registration is intentionally best-effort: a rerun of the capture command
# should log into the already-created dedicated account instead.
registration_response="$(json_request POST "$api_base_url/Account/Register" \
  "$registration_payload" 2>/dev/null || true)"

token="$(jq -r '.data.token // empty' <<<"$registration_response")"
if [[ -z "$token" ]]; then
  login_payload="$(jq -cn \
    --arg username "$username" \
    --arg password "$password" \
    '{username: $username, password: $password}')"
  login_response="$(json_request POST "$api_base_url/Account/Login" \
    "$login_payload")"
  token="$(jq -er '.data.token // empty' <<<"$login_response")" || {
    printf 'listing seed: login did not return a token for the capture account\n' >&2
    exit 1
  }
fi

auth_header="Authorization: Bearer $token"
latest_response="$(curl --silent --show-error --fail --retry 2 --connect-timeout 10 \
  --max-time 30 "$api_base_url/Notes/MyLatest/100/1" \
  -H "$auth_header")"

while IFS= read -r note_id; do
  [[ -n "$note_id" ]] || continue
  curl --silent --show-error --fail --retry 2 --connect-timeout 10 \
    --max-time 30 -X DELETE "$api_base_url/Note/Delete/$note_id" \
    -H "$auth_header" >/dev/null
done < <(
  jq -r --arg marker "$marker" \
    '.data.dataList[]? | select((.content // "") | contains($marker)) | .id' \
    <<<"$latest_response"
)

declare -a note_ids=()
declare -a tag_names=(
  walks photography recipes weeknight journaling weekend reading ideas
  habits wellbeing garden nature
)
markdown_note_id=""

post_note() {
  local time="$1"
  local markdown="$2"
  local content="$3"
  local payload response note_id

  payload="$(jq -cn \
    --arg content "$content" \
    --arg publish_date_time "$capture_date $time" \
    --arg timezone_id "$timezone" \
    --argjson is_markdown "$markdown" \
    '{content: $content, isPrivate: true, isMarkdown: $is_markdown,
      publishDateTime: $publish_date_time, timezoneId: $timezone_id}')"
  response="$(json_request POST "$api_base_url/api/NoteV2" "$payload" \
    -H "$auth_header")"
  note_id="$(jq -er '.data.id // empty' <<<"$response")" || {
    printf 'listing seed: note creation returned no id\n' >&2
    exit 1
  }
  note_ids+=("$note_id")
  if [[ "$markdown" == true ]]; then
    markdown_note_id="$note_id"
  fi
}

post_note '09:10:00' false \
  $'Golden-hour walk\n\nThe harbour turned copper after the rain. I took the long way home and saved a few quiet minutes for myself.\n\n#walks #photography #'"$marker"
post_note '10:25:00' false \
  $'Market flowers\n\nA bright bunch of ranunculus, a warm loaf, and a conversation with the florist about early summer colours.\n\n#garden #nature #'"$marker"
post_note '11:40:00' true \
  $'# A gentle Saturday\n\n**Three small joys**\n\n- Coffee on the balcony\n- A chapter before lunch\n- Time to make plans slowly\n\n> Small rituals make a day feel like yours.\n\n#journaling #weekend #'"$marker"
post_note '13:05:00' false \
  $'Reading list\n\nI want to revisit the essay on attention, then make a note of the sentence that stays with me.\n\n#reading #ideas #'"$marker"
post_note '15:20:00' false \
  $'Screen-free morning\n\nTomorrow: leave the phone charging in the hall, walk to the bakery, and write the first page by hand.\n\n#habits #wellbeing #'"$marker"
post_note '18:45:00' false \
  $'Weeknight recipe\n\nRoasted tomatoes, lemon, basil, and enough leftovers for tomorrow. The simple version was the best version.\n\n#recipes #weeknight #'"$marker"

metadata_path="$evidence_dir/seed.json"
note_ids_json="$(printf '%s\n' "${note_ids[@]}" | jq -R . | jq -s .)"
tags_json="$(printf '%s\n' "${tag_names[@]}" | jq -R . | jq -s .)"
jq -n \
  --arg username "$username" \
  --arg capture_date "$capture_date" \
  --arg marker "$marker" \
  --arg markdown_note_id "$markdown_note_id" \
  --argjson note_ids "$note_ids_json" \
  --argjson tags "$tags_json" \
  '{username: $username, captureDate: $capture_date, marker: $marker,
    noteIds: $note_ids, markdownNoteId: $markdown_note_id, tags: $tags}' \
  >"$metadata_path"

printf 'listing seed: account=%s date=%s notes=%s markdown_note=%s\n' \
  "$username" "$capture_date" "${#note_ids[@]}" "$markdown_note_id"
printf 'listing seed: metadata=%s\n' "$metadata_path"
