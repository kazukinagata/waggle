#!/usr/bin/env bash
# run.sh — behavior-pinning tests for notion-provider scripts/check-relation-sync.sh.
# The IDs are the real ones of a Tasks DB whose Parent Task / Blocked By were synced to themselves
# (2026-12) and of the same DB after they were given separate reverse properties. Requires bash + jq.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../../skills/notion-provider/scripts/check-relation-sync.sh"
PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

DS="collectionProperty://866fbd5c-092c-4e72-993c-9d059adfc9ba"
ROW='{"properties":{"Parent Task":{"id":"%5D%60%3A%5B","type":"relation","relation":[]},"Blocked By":{"id":"s%5Dxl","type":"relation","relation":[]}}}'

# check <name> <input-json> <expected "name=state,..." in field order> <expected ok>
check() {
  local f out got okv
  f="$(mktemp)"; printf %s "$2" >"$f"
  out="$(bash "$SCRIPT" "$f" 2>&1)"; rm -f "$f"
  got="$(jq -r '[.fields[] | "\(.name)=\(.state)"] | join(",")' <<<"$out" 2>/dev/null)" || { no "$1" "non-JSON: $out"; return; }
  okv="$(jq -r .ok <<<"$out")"
  if [ "$got" != "$3" ]; then no "$1" "fields='$got' expected='$3'"; return; fi
  if [ "$okv" != "$4" ]; then no "$1" "ok=$okv expected=$4"; return; fi
  ok "$1"
}

check "both synced to themselves -> self_synced, not ok" \
  "{\"state\":{\"name\":\"Tasks\",\"schema\":{\"Parent Task\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/XWA6Ww\"},\"Blocked By\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/c114bA\"}}},\"row\":$ROW}" \
  "Parent Task=self_synced,Blocked By=self_synced" false

check "separate reverse properties (Sub-tasks / Blocking) -> two_way, ok" \
  "{\"state\":{\"name\":\"Tasks\",\"schema\":{\"Parent Task\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/ej5nXQ\"},\"Blocked By\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/eVN0eQ\"},\"Sub-tasks\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/XWA6Ww\"},\"Blocking\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/c114bA\"}}},\"row\":$ROW}" \
  "Parent Task=two_way,Blocked By=two_way" true

check "only one of the two synced to itself -> not ok" \
  "{\"state\":{\"name\":\"Tasks\",\"schema\":{\"Parent Task\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/ej5nXQ\"},\"Blocked By\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/c114bA\"}}},\"row\":$ROW}" \
  "Parent Task=two_way,Blocked By=self_synced" false

check "one-way relations -> one_way, ok (row not needed)" \
  '{"state":{"schema":{"Parent Task":{"type":"relation"},"Blocked By":{"type":"relation"}}},"row":null}' \
  "Parent Task=one_way,Blocked By=one_way" true

check "two-way but no row -> unknown, ok (cannot tell, does not block)" \
  "{\"state\":{\"name\":\"Tasks\",\"schema\":{\"Parent Task\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/XWA6Ww\"},\"Blocked By\":{\"type\":\"relation\"}}},\"row\":null}" \
  "Parent Task=unknown,Blocked By=one_way" true

# An ID whose base64 needs the URL-safe alphabet: ">>>?" -> standard "Pj4+Pw==", URL-safe "Pj4-Pw".
check "URL-safe base64 in propertyUrl is compared in the standard alphabet" \
  '{"state":{"schema":{"Parent Task":{"type":"relation","propertyUrl":"collectionProperty://x/Pj4-Pw"},"Blocked By":{"type":"relation"}}},"row":{"properties":{"Parent Task":{"id":"%3E%3E%3E%3F"}}}}' \
  "Parent Task=self_synced,Blocked By=one_way" false

check "Parent Task absent (optional) is not reported" \
  '{"state":{"schema":{"Title":{"type":"title"},"Blocked By":{"type":"relation"}}},"row":null}' "Blocked By=one_way" true

# Parent Task and Blocked By as the two ends of one relation: each one's synced ID is the other's own ID.
check "Parent Task synced to Blocked By (and back) -> cross_synced, not ok" \
  "{\"state\":{\"schema\":{\"Parent Task\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/c114bA\"},\"Blocked By\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/XWA6Ww\"}}},\"row\":$ROW}" \
  "Parent Task=cross_synced,Blocked By=cross_synced" false

ROWGA='{"properties":{"Parent Task":{"id":"%5D%60%3A%5B"},"Blocked By":{"id":"s%5Dxl"},"Group Anchor":{"id":"gA%3F"},"Sub-tasks":{"id":"z%3Eg%5D"}}}'
check "Blocked By synced to Group Anchor -> cross_synced; Parent Task to Sub-tasks -> two_way" \
  "{\"state\":{\"schema\":{\"Parent Task\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/ej5nXQ\"},\"Blocked By\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/Z0E_\"}}},\"row\":$ROWGA}" \
  "Parent Task=two_way,Blocked By=cross_synced" false

# A synced ID whose standard base64 contains "/" ("gA?" -> "Z0E/"): only the URL prefix is stripped.
check "standard-base64 synced ID with a slash -> still compared whole" \
  "{\"state\":{\"schema\":{\"Blocked By\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/Z0E/\"}}},\"row\":{\"properties\":{\"Blocked By\":{\"id\":\"gA%3F\"}}}}" \
  "Blocked By=self_synced" false

out="$(f="$(mktemp)"; printf %s "{\"state\":{\"schema\":{\"Parent Task\":{\"type\":\"relation\",\"propertyUrl\":\"$DS/ej5nXQ\"},\"Blocked By\":{\"type\":\"relation\"}}},\"row\":$ROWGA}" >"$f"; bash "$SCRIPT" "$f"; rm -f "$f")"
[ "$(jq -r '.fields[0].reverse' <<<"$out")" = "Sub-tasks" ] && ok "two_way names its reverse property" || no "two_way names its reverse property" "$out"

if bash "$SCRIPT" /nonexistent.json >/dev/null 2>&1; then no "missing input -> exit 1" "exit 0"; else ok "missing input -> exit 1"; fi
# fails closed on input of the wrong shape (each would otherwise report ok without checking anything)
reject() {
  local f; f="$(mktemp)"; printf %s "$2" >"$f"
  if bash "$SCRIPT" "$f" >/dev/null 2>&1; then no "$1" "exit 0"; else ok "$1"; fi
  rm -f "$f"
}
reject "no state -> non-zero exit" '{"row":null}'
reject "schema object passed without the state wrapper -> non-zero exit" \
  '{"schema":{"Blocked By":{"type":"relation","propertyUrl":"collectionProperty://x/c114bA"}},"row":null}'
reject "whole state passed as state.schema (nested one level too deep) -> non-zero exit" \
  '{"state":{"schema":{"name":"Tasks","schema":{"Blocked By":{"type":"relation"}}}},"row":null}'
reject "Blocked By missing from the schema -> non-zero exit" '{"state":{"schema":{"Title":{"type":"title"}}},"row":null}'

echo "---"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
