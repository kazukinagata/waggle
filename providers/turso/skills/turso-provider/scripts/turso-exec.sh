#!/usr/bin/env bash
# Execute SQL statement(s) against a Turso database via HTTP pipeline API.
#
# Usage: turso-exec.sh <sql_statement> [sql_statement2] ...
#
# Environment:
#   TURSO_URL        (required) — Turso database URL (https://db-name-org.turso.io; the libsql://
#                      form that Turso shows is accepted too)
#   TURSO_AUTH_TOKEN (required) — Turso authentication token
#
# Environment (optional):
#   TURSO_KEEP_OPEN=1 — do not close the stream; the response's baton continues it
#                      (send the next call to the response's base_url when it has one)
#   TURSO_BATON      — continue the stream an earlier call left open
#
# Output:
#   JSON response from Turso pipeline API

set -euo pipefail

if [ $# -eq 0 ]; then
  echo "Usage: turso-exec.sh <sql_statement> [sql_statement2] ..." >&2
  exit 1
fi

if [ -z "${TURSO_URL:-}" ]; then
  echo "Error: TURSO_URL environment variable is not set." >&2
  exit 1
fi

if [ -z "${TURSO_AUTH_TOKEN:-}" ]; then
  echo "Error: TURSO_AUTH_TOKEN environment variable is not set." >&2
  exit 1
fi

# Turso shows the URL as libsql://…; the HTTP API is the same host over https.
TURSO_URL="${TURSO_URL/#libsql:\/\//https://}"
TURSO_URL="${TURSO_URL%/}"

if ! command -v jq &>/dev/null; then
  echo "Error: jq is required but not installed." >&2
  exit 1
fi

# Build requests array
REQUESTS="[]"
for sql in "$@"; do
  REQUESTS=$(echo "$REQUESTS" | jq --arg s "$sql" '. + [{"type": "execute", "stmt": {"sql": $s}}]')
done

# Add close request, unless the caller keeps the stream open for a later call
# (TURSO_KEEP_OPEN=1; the response's "baton" names the stream).
if [ "${TURSO_KEEP_OPEN:-}" != "1" ]; then
  REQUESTS=$(echo "$REQUESTS" | jq '. + [{"type": "close"}]')
fi

# TURSO_BATON continues a stream left open by an earlier call: an open transaction
# there is still open. A stream that is not continued times out and rolls it back.
if [ -n "${TURSO_BATON:-}" ]; then
  BODY=$(jq -n --argjson r "$REQUESTS" --arg b "$TURSO_BATON" '{"baton": $b, "requests": $r}')
else
  BODY=$(jq -n --argjson r "$REQUESTS" '{"requests": $r}')
fi

response=$(curl -s -w "\n%{http_code}" -X POST "${TURSO_URL}/v2/pipeline" \
  -H "Authorization: Bearer ${TURSO_AUTH_TOKEN}" \
  -H "Content-Type: application/json" \
  -d "$BODY") || { rc=$?; echo "Error: could not reach ${TURSO_URL} (curl exit ${rc})" >&2; exit 1; }

http_code=$(echo "$response" | tail -1)
response_body=$(echo "$response" | sed '$d')

if [ "$http_code" -ne 200 ]; then
  echo "Error: Turso API returned HTTP ${http_code}" >&2
  echo "$response_body" >&2
  exit 1
fi

echo "$response_body"
