#!/usr/bin/env bash
set -euo pipefail

firebase=(npx --yes firebase-tools@13.35.1)
preview="$("${firebase[@]}" hosting:channel:deploy production-check \
  --project "$PROJECT_ID" --expires 7d --non-interactive --json)"
preview_url="$(jq -er '[.result[] | .url] | if length == 1 then .[0] else error("Expected one preview URL") end' <<< "$preview")"
echo "Firebase preview: $preview_url" >> "$GITHUB_STEP_SUMMARY"
python3 scripts/check_firebase_web.py "$preview_url" "${1:-}"
"${firebase[@]}" deploy --only hosting --project "$PROJECT_ID" --non-interactive
live_url="https://$PROJECT_ID.web.app"
python3 scripts/check_firebase_web.py "$live_url" "${1:-}"
echo "Firebase production: $live_url${1:+ ($1)}" >> "$GITHUB_STEP_SUMMARY"
