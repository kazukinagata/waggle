#!/usr/bin/env bash
# run.sh — behavior-pinning tests for scripts/verdict-line.sh, the single
# implementation of the Quality Verdict hash and the v2 / v3 line.
#
# The v2 cases are the compatibility guard: with no review perspective, the hash and
# the line must be byte-identical to the v2 definition in the protocol spec, or every
# existing verdict would turn stale on upgrade. Requires bash, jq, sha256sum.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/verdict-line.sh"
unset WAGGLE_REVIEW_PERSPECTIVE   # each call below sets the perspective it means
PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

tmp="$(mktemp -d)" && [ -d "$tmp" ] || { echo "cannot create a temporary directory" >&2; exit 1; }
trap 'rm -rf "$tmp"' EXIT
IN="$tmp/in.json"
jq -n '{title:"Fix login", description:"Users cannot log in after the 2FA change.\nRestore login.",
        acceptanceCriteria:"- npm test passes\n- login works", executionPlan:"1. edit src/auth.ts\n2. npm test",
        context:"Requested by Aiko in #dev"}' >"$IN"
# The v2 reference, computed the way the spec defines it (independent of the script).
ref() { printf '%s' "Fix login|Users cannot log in after the 2FA change.
Restore login.|- npm test passes
- login works|1. edit src/auth.ts
2. npm test|Requested by Aiko in #dev|$1" | sha256sum | cut -c1-8; }
REF_V2="$(ref irc-6axis)"
REF_V1="$(printf '%s' "Fix login|Users cannot log in after the 2FA change.
Restore login.|- npm test passes
- login works|1. edit src/auth.ts
2. npm test" | sha256sum | cut -c1-8)"

with_verdict() { jq --arg v "$1" '.qualityVerdict = $v' "$IN" >"$tmp/c.json"; }
# chk <name> <env-perspective> <verdict-line> <jq-expr that must be true>
chk() {
  local out
  with_verdict "$3"
  out="$(WAGGLE_REVIEW_PERSPECTIVE="$2" bash "$SCRIPT" check "$tmp/c.json" 2>&1)" || { no "$1" "exit $?: $out"; return; }
  if jq -e "$4" <<<"$out" >/dev/null 2>&1; then ok "$1"; else no "$1" "$out"; fi
}
# prod <name> <env> <verdict> <skip-or-empty> <expected line regex>
prod() {
  local out
  out="$(WAGGLE_REVIEW_PERSPECTIVE="$2" bash "$SCRIPT" produce "$IN" "$3" $4 2>&1)" || { no "$1" "exit: $out"; return; }
  if [[ "$out" =~ $5 ]]; then ok "$1"; else no "$1" "got: $out"; fi
}
TS='@[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z'

# --- produce -----------------------------------------------------------------
prod "no perspective -> v2 line, hash identical to the v2 definition" "" PASS "" "^PASS hash=$REF_V2 $TS v2\$"
prod "non-PASS without perspective -> v2" "" NEEDS_REFINEMENT "" "^NEEDS_REFINEMENT hash=$REF_V2 $TS v2\$"
prod "perspective set -> v3 rp=<id>, rubric irc-6axis+<id>" "sh-3f9a2c1e" PASS "" "^PASS hash=$(ref irc-6axis+sh-3f9a2c1e) $TS v3 rp=sh-3f9a2c1e\$"
prod "worthiness skip with perspective -> v3 rp=skip, rubric irc-skip" "sh-3f9a2c1e" PASS skip "^PASS hash=$(ref irc-skip) $TS v3 rp=skip\$"
prod "worthiness skip without perspective -> ordinary v2" "" PASS skip "^PASS hash=$REF_V2 $TS v2\$"

# A set but malformed perspective must not fall back to v2: nothing on stdout, exit 1.
for bad in "SH-UPPER" "-lead" "has space" "skip" "$(printf 'a%.0s' {1..41})" "$(printf 'ok\nbad')"; do
  out="$(WAGGLE_REVIEW_PERSPECTIVE="$bad" bash "$SCRIPT" produce "$IN" PASS 2>/dev/null)"; rc=$?
  if [ "$rc" = 1 ] && [ -z "$out" ]; then ok "malformed perspective '$bad' -> refused"; else no "malformed perspective '$bad'" "rc=$rc out=$out"; fi
done
out="$(WAGGLE_REVIEW_PERSPECTIVE="$(printf 'a%.0s' {1..40})" bash "$SCRIPT" produce "$IN" PASS 2>&1)" \
  && ok "40-character id accepted" || no "40-character id accepted" "$out"
out="$(bash "$SCRIPT" produce "$IN" NEEDS_REFINEMENT skip 2>/dev/null)" && no "skip line must be PASS" "$out" || ok "skip line must be PASS"

# Round trip: what produce writes, check accepts as current.
line="$(WAGGLE_REVIEW_PERSPECTIVE=sh-1 bash "$SCRIPT" produce "$IN" PASS)"
chk "round trip v3" sh-1 "$line" '.wellformed and .version==3 and .rp=="sh-1" and .hash_match and .perspective_current'
line="$(bash "$SCRIPT" produce "$IN" PASS)"
chk "round trip v2" "" "$line" '.wellformed and .version==2 and .rp==null and .hash_match and .perspective_current'

# --- normalization -------------------------------------------------------------
jq '.title = "Fix login  \t" | .acceptanceCriteria = "- npm test passes\r\n- login works\r\n" | .context = null' "$IN" >"$tmp/n.json"
jq '.context = ""' "$IN" >"$tmp/n2.json"
a="$(bash "$SCRIPT" produce "$tmp/n.json" PASS | cut -d' ' -f2)"; b="$(bash "$SCRIPT" produce "$tmp/n2.json" PASS | cut -d' ' -f2)"
[ "$a" = "$b" ] && ok "CRLF, trailing whitespace and null Context normalize" || no "normalization" "$a vs $b"

# --- shasum fallback (macOS has no sha256sum) ------------------------------------
if command -v shasum >/dev/null 2>&1; then
  mkdir -p "$tmp/bin"
  for t in bash jq shasum cut date cat; do ln -sf "$(command -v $t)" "$tmp/bin/$t"; done
  out="$(PATH="$tmp/bin" bash "$SCRIPT" produce "$IN" PASS 2>&1)"
  [[ "$out" =~ ^PASS\ hash=$REF_V2\  ]] && ok "shasum fallback gives the same hash" || no "shasum fallback" "$out"
else
  echo "SKIP: shasum not installed; fallback not exercised"
fi

# --- check ------------------------------------------------------------------------
chk "v2 hit, no perspective" "" "PASS hash=$REF_V2 @2026-06-10T10:42:00Z v2" '.hash_match and .perspective_current and .current_perspective==null'
chk "v2 while a perspective is active -> other perspective" sh-1 "PASS hash=$REF_V2 @2026-06-10T10:42:00Z v2" '.hash_match and (.perspective_current==false)'
chk "v3 same id -> current" sh-1 "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3 rp=sh-1" '.hash_match and .perspective_current'
chk "v3 other id, content unchanged -> hash matches, not current" sh-2 "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3 rp=sh-1" '.hash_match and (.perspective_current==false) and .current_perspective=="sh-2"'
chk "v3 while no perspective is active -> not current" "" "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3 rp=sh-1" '.hash_match and (.perspective_current==false)'
chk "v3 content changed -> stale" sh-1 "PASS hash=$(ref irc-6axis+sh-0) @2026-12-10T00:00:00Z v3 rp=sh-1" '.wellformed and (.hash_match==false)'
chk "v3 hash computed with irc-6axis (rp ignored) -> stale" sh-1 "PASS hash=$REF_V2 @2026-12-10T00:00:00Z v3 rp=sh-1" '(.hash_match==false)'
chk "v3 unknown trailing key tolerated" sh-1 "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3 note=x rp=sh-1" '.wellformed and .hash_match'
chk "v3 without rp -> malformed" sh-1 "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3" '(.wellformed==false) and .hash_match==null'
chk "v3 with two rp -> malformed" sh-1 "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3 rp=sh-1 rp=sh-1" '(.wellformed==false)'
chk "v3 with malformed rp -> malformed" "" "PASS hash=$(ref irc-6axis+SH) @2026-12-10T00:00:00Z v3 rp=SH" '(.wellformed==false)'
chk "v3 rp=skip -> irc-skip hash, perspective not applicable" sh-1 "PASS hash=$(ref irc-skip) @2026-12-10T00:00:00Z v3 rp=skip" '.hash_match and .rp=="skip" and .perspective_current==null'
chk "v2 rp= key is an ignored trailing key" "" "PASS hash=$REF_V2 @2026-06-10T10:42:00Z v2 rp=sh-1" '.wellformed and .rp==null and .hash_match'
chk "v1 validated against the legacy hash" "" "PASS hash=$REF_V1 @2026-06-10T10:42:00Z v1" '.version==1 and .hash_match and .perspective_current==null'
# v1 was defined over the raw fields: trailing whitespace is part of its hash.
jq '.acceptanceCriteria += "\n"' "$IN" >"$tmp/v1raw.json"
V1RAW="$(printf '%s' "Fix login|Users cannot log in after the 2FA change.
Restore login.|- npm test passes
- login works
|1. edit src/auth.ts
2. npm test" | sha256sum | cut -c1-8)"
out="$(jq --arg v "PASS hash=$V1RAW @2026-06-10T10:42:00Z v1" '.qualityVerdict=$v' "$tmp/v1raw.json" >"$tmp/c.json"; bash "$SCRIPT" check "$tmp/c.json" 2>&1)"
if jq -e '.version==1 and .hash_match' <<<"$out" >/dev/null 2>&1; then ok "v1 hashed over the raw fields (trailing newline kept)"; else no "v1 hashed over the raw fields" "$out"; fi
chk "v1 with a v2 hash -> mismatch" "" "PASS hash=$REF_V2 @2026-06-10T10:42:00Z v1" '.version==1 and (.hash_match==false)'
chk "unknown version v4 -> malformed" "" "PASS hash=$REF_V2 @2026-06-10T10:42:00Z v4" '(.wellformed==false) and .version==4'
chk "mnemonic hash -> malformed" "" "PASS hash=line0612a @2026-06-10T10:42:00Z v2" '(.wellformed==false)'
chk "empty field -> malformed, no verdict" "" "" '(.wellformed==false) and .verdict==null'
# A stored token is never glob-expanded: with a file named rp=sh-1 in the working
# directory, rp=sh-* must stay malformed rather than turn into rp=sh-1.
( cd "$tmp" && : > "rp=sh-1" && with_verdict "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3 rp=sh-*" \
  && out="$(WAGGLE_REVIEW_PERSPECTIVE=sh-1 bash "$SCRIPT" check "$tmp/c.json")" \
  && jq -e '.wellformed==false' <<<"$out" >/dev/null ) && ok "rp=sh-* is not glob-expanded" || no "rp=sh-* is not glob-expanded" "$out"
chk "v3 with a newline before rp parses the same" sh-1 "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3
rp=sh-1" '.wellformed and .hash_match'
chk "carriage return before rp is whitespace, as in the line regex" sh-1 "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3"$'\r'"rp=sh-1" '.wellformed and .hash_match'
chk "malformed perspective: check still verifies, reports the error, never current" "BAD ID" "PASS hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3 rp=sh-1" '.hash_match and (.perspective_current==false) and (.perspective_error|type=="string") and .current_perspective==null'
chk "malformed perspective: v2 line is not current either" "BAD ID" "PASS hash=$REF_V2 @2026-06-10T10:42:00Z v2" '.hash_match and (.perspective_current==false)'
chk "trailing token grammar matches Layer 1 (=note=x is a key=value token)" "" "PASS hash=$REF_V2 @2026-06-10T10:42:00Z v2 =note=x" '.wellformed and .hash_match'
chk "NEEDS_REFINEMENT v3 parses" sh-1 "NEEDS_REFINEMENT hash=$(ref irc-6axis+sh-1) @2026-12-10T00:00:00Z v3 rp=sh-1" '.verdict=="NEEDS_REFINEMENT" and .hash_match'

echo "---- $PASS passed, $FAIL failed ----"
[ "$FAIL" -eq 0 ]
