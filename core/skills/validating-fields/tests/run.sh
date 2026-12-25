#!/usr/bin/env bash
# run.sh — behavior-pinning tests for validate-task-fields.sh.
#
# This suite is the drift guard between the script, SKILL.md's Validation Rules
# table, and references/quality-rubric.md: every documented rule has at least one
# fixture here. If the docs and the script disagree, these tests are the arbiter.
# Any change to the script or the rule docs must update this file in the same
# commit (see SKILL.md "Drift guard").
#
# Requires bash + jq. Exit 0 only if every case passes.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/validate-task-fields.sh"

PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

# Baseline task: everything a Ready/In Progress transition needs. Tests override
# individual fields via jq-merge to isolate the rule under test.
BASE='{
  "description": "Implement the foo endpoint so that it returns 200 and renders output correctly for users",
  "acceptanceCriteria": "Run npm test; /src/foo.ts returns 200 and displays the result",
  "executionPlan": "1. edit /src/foo.ts 2. npm test",
  "issuer": true,
  "assigneeCount": 1,
  "priority": "P2",
  "executor": "ai",
  "workingDirectory": "/work/repo",
  "createdAt": "2026-05-01T00:00:00.000Z",
  "qualityVerdict": ""
}'

# run <name> <target> <json-override> <expect-valid:true|false> [expect-rule] [expect-kind:errors|warnings]
run() {
  local name="$1" target="$2" override="$3" expect="$4" rule="${5:-}" kind="${6:-errors}"
  local f out valid
  f="$(mktemp)"
  jq -nc --argjson base "$BASE" --argjson o "$override" '$base * $o' >"$f"
  out="$(bash "$SCRIPT" "$target" "$f")"; rm -f "$f"
  if ! jq -e . <<<"$out" >/dev/null 2>&1; then no "$name" "non-JSON: $out"; return; fi
  valid="$(jq -r '.valid' <<<"$out")"
  if [ "$valid" != "$expect" ]; then no "$name" "valid=$valid expected=$expect; $out"; return; fi
  if [ -n "$rule" ] && ! jq -e --arg r "$rule" ".${kind}[]|select(.rule==\$r)" <<<"$out" >/dev/null; then
    no "$name" "missing $kind rule '$rule'; $out"; return
  fi
  ok "$name"
}

# absent <name> <target> <json-override> <rule> [kind] — the rule must NOT fire.
absent() {
  local name="$1" target="$2" override="$3" rule="$4" kind="${5:-warnings}"
  local f out
  f="$(mktemp)"
  jq -nc --argjson base "$BASE" --argjson o "$override" '$base * $o' >"$f"
  out="$(bash "$SCRIPT" "$target" "$f")"; rm -f "$f"
  if ! jq -e . <<<"$out" >/dev/null 2>&1; then no "$name" "non-JSON: $out"; return; fi
  if jq -e --arg r "$rule" ".${kind}[]|select(.rule==\$r)" <<<"$out" >/dev/null; then
    no "$name" "unexpected $kind rule '$rule'; $out"; return
  fi
  ok "$name"
}

# ---------------------------------------------------------------------------
# Baseline
# ---------------------------------------------------------------------------
run "Ready + baseline task -> valid" Ready '{}' true
run "Cancelled + baseline -> valid" Cancelled '{}' true

# ---------------------------------------------------------------------------
# Language independence (v3.0.0 regression — semantic_quality removal)
# A well-specified AC written entirely in Japanese must pass Ready: Layer 1 is
# structural-only and must never judge AC content by English keyword lists.
# ---------------------------------------------------------------------------
run "Ready + pure-Japanese AC -> valid" Ready \
  '{"acceptanceCriteria":"完成版のブランチが下書きテーマとして管理画面に存在し、マーチャントがテーマエディタ上で内容を確認済みであること"}' true
run "Ready + pure-Japanese AC and EP -> valid" Ready \
  '{"acceptanceCriteria":"定例でマーチャントと構成を確認し、確定版のマージが完了している","executionPlan":"1. 下書きテーマを作成する 2. 定例で内容を確認する 3. 確定版のマージを依頼する"}' true

# ---------------------------------------------------------------------------
# Description rules
# ---------------------------------------------------------------------------
run "Ready + empty Description -> invalid" Ready '{"description":""}' false required_non_empty
run "Ready + short Description (<50 chars) -> invalid" Ready '{"description":"Fix the bug quickly"}' false min_length
run "Blocked + empty Description -> invalid" Blocked '{"description":""}' false required_non_empty

# ---------------------------------------------------------------------------
# AC / EP required
# ---------------------------------------------------------------------------
run "Ready + empty AC -> invalid" Ready '{"acceptanceCriteria":""}' false required_non_empty
run "Ready + empty EP -> invalid" Ready '{"executionPlan":""}' false required_non_empty
run "Blocked + empty AC -> invalid" Blocked '{"acceptanceCriteria":""}' false required_non_empty

# ---------------------------------------------------------------------------
# Reserved placeholders (structural rule: any of the four strings blocks Ready+)
# ---------------------------------------------------------------------------
run "Ready + [DRAFT-AC] in AC -> invalid" Ready \
  '{"acceptanceCriteria":"[DRAFT-AC] branch exists for designer and merchant editing"}' false placeholder_present
run "Ready + [NEEDS-REFINE] in AC -> invalid" Ready \
  '{"acceptanceCriteria":"[NEEDS-REFINE] Run npm test; /src/foo.ts returns 200"}' false placeholder_present
run "Ready + [DRAFT-EP] in EP -> invalid" Ready \
  '{"executionPlan":"[DRAFT-EP] 1. (to be refined by planning agent) 2. ..."}' false placeholder_present
run "Ready + [DRAFT-EP] left inside AC -> invalid" Ready \
  '{"acceptanceCriteria":"[DRAFT-EP] leftover stub text that was pasted into the wrong field"}' false placeholder_present
run "In Progress + [NEEDS-REFINE] in EP -> invalid" "In Progress" \
  '{"executionPlan":"[NEEDS-REFINE] 1. edit /src/foo.ts 2. npm test"}' false placeholder_present
run "Backlog + [DRAFT-AC] -> valid (placeholders gate Ready+ only)" Backlog \
  '{"acceptanceCriteria":"[DRAFT-AC] stub"}' true
# [INFERRED] became protocol-reserved and Ready-blocking in v4.0.0. It marks an
# unresolved assertion — a line traceable to neither the issuer's words nor a
# citable source. The ingest path was already writing it onto tasks that reached
# Ready as an "audit trail"; that is exactly the state this now prevents.
run "Ready + [INFERRED] in AC -> invalid" Ready \
  '{"acceptanceCriteria":"[INFERRED] the staging site refreshes hourly"}' false placeholder_present
run "Ready + [INFERRED] in EP -> invalid" Ready \
  '{"executionPlan":"1. edit /src/foo.ts 2. [INFERRED] notify the release channel"}' false placeholder_present
run "In Progress + [INFERRED] in AC -> invalid" "In Progress" \
  '{"acceptanceCriteria":"[INFERRED] the client uses the v2 endpoint"}' false placeholder_present
run "Backlog + [INFERRED] -> valid (Backlog is where an unresolved line belongs)" Backlog \
  '{"acceptanceCriteria":"[INFERRED] the client uses the v2 endpoint"}' true
# [LOW CONFIDENCE] was never a reserved prefix and is removed in v4.0.0: it must
# not be treated as one, or every task mentioning the phrase would be blocked.
run "Ready + [LOW CONFIDENCE] text -> valid (never reserved)" Ready \
  '{"acceptanceCriteria":"Run npm test; the [LOW CONFIDENCE] label is removed from the dashboard"}' true

# ---------------------------------------------------------------------------
# Quality Verdict integrity (format + PASS gate)
# ---------------------------------------------------------------------------
run "Ready + fabricated mnemonic hash -> invalid" Ready \
  '{"qualityVerdict":"PASS hash=line0612a @2026-06-10T00:00:00Z v1"}' false verdict_format
run "Ready + well-formed v2 PASS -> valid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v2"}' true
run "Ready + NEEDS_REFINEMENT -> invalid" Ready \
  '{"qualityVerdict":"NEEDS_REFINEMENT hash=abc12345 @2026-06-10T10:42:00Z v1"}' false verdict_not_pass
run "Ready + REJECT -> invalid" Ready \
  '{"qualityVerdict":"REJECT hash=abc12345 @2026-06-10T10:42:00Z v1"}' false verdict_not_pass
run "Ready + no verdict -> valid (warning only)" Ready '{"qualityVerdict":""}' true
run "Ready + no verdict -> verdict_recommended warning" Ready '{"qualityVerdict":""}' true verdict_recommended warnings
run "Ready + whitespace-only verdict -> valid (treated absent)" Ready '{"qualityVerdict":"   "}' true
run "In Progress + fabricated hash -> invalid" "In Progress" \
  '{"qualityVerdict":"PASS hash=menu0001x @2026-06-10T00:00:00Z v1"}' false verdict_format
run "Backlog + fabricated hash -> valid (not checked)" Backlog \
  '{"qualityVerdict":"PASS hash=line0612a @x v1"}' true
# Legacy tolerance: v2.x lines carry a suppressed-until key. Suppression was
# removed in v3.0.0, but parsers MUST NOT reject unknown trailing keys, so
# existing DB values keep parsing (the key carries no semantics anymore).
run "Ready + legacy suppressed-until key tolerated" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v2 suppressed-until=2026-06-17T10:42:00Z"}' true
run "In Progress + legacy suppressed-until key on a v1 line tolerated" "In Progress" \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v1 suppressed-until=2026-06-17T10:42:00Z"}' true
run "Ready + PASS v2 w/ unknown trailing key -> valid (forward-compat)" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v2 newkey=foo"}' true
run "Ready + fabricated hash w/ trailing key -> invalid" Ready \
  '{"qualityVerdict":"PASS hash=line0612a @2026-06-10T00:00:00Z v1 extra=1"}' false verdict_format

# ---------------------------------------------------------------------------
# Verdict format version and the migration window (v4.0.0)
#
# Ready requires v2 — that is where a task first claims "an executor can start
# without asking back", and a v1 verdict was produced under the five-axis rubric
# and so was never evaluated on Fidelity. In Progress and beyond still accept v1:
# dispatch is cache-only and cannot fall back to a live review, so rejecting v1
# there would strand every already-Ready task.
# ---------------------------------------------------------------------------
run "Ready + legacy v1 PASS -> invalid (stale rubric)" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v1"}' false verdict_stale_format
run "In Progress + legacy v1 PASS -> valid (migration window)" "In Progress" \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v1"}' true
run "In Progress + v2 PASS -> valid" "In Progress" \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v2"}' true
run "Backlog + legacy v1 PASS -> valid (below the gate)" Backlog \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v1"}' true
# A v1 line that is also non-PASS fails on the PASS rule, which is checked first —
# pinning the order so the user is told the actionable thing (refine it), not that
# the format is stale.
run "Ready + v1 NEEDS_REFINEMENT -> invalid on verdict_not_pass, not format" Ready \
  '{"qualityVerdict":"NEEDS_REFINEMENT hash=abc12345 @2026-06-10T10:42:00Z v1"}' false verdict_not_pass
# A malformed line fails on shape before either rule — version is meaningless on a
# line that did not parse.
run "Ready + malformed v2 line -> invalid on verdict_format" Ready \
  '{"qualityVerdict":"PASS hash=notahex1 @2026-06-10T10:42:00Z v2"}' false verdict_format
# An unknown future version is not v2, so Ready rejects it rather than assuming
# forward compatibility on the one field where guessing wrong hides a stale rubric.
# The re-review path: a caller producing a verdict omits the field, so a legacy v1
# task is structurally valid and the Reviewer can run and mint a v2 verdict. If
# this ever fails, the migration window is a dead end — a v1 Ready task would be
# rejected for being v1 and could never be re-reviewed out of it.
run "Ready + verdict omitted -> valid (re-review pre-check)" Ready \
  '{"qualityVerdict":""}' true
run "Ready + verdict omitted -> only a warning, never verdict_stale_format" Ready \
  '{"qualityVerdict":""}' true verdict_recommended warnings
run "Ready + v4 PASS -> invalid (not v2 or v3)" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v4 rp=sh-1"}' false verdict_stale_format
# Exactly three versions are defined. The shape regex accepts any v[0-9]+ because the
# format requires tolerating unknown TRAILING KEYS, not unknown versions — an
# unknown version's hash was computed over an unknown input, so accepting it would
# admit a verdict nobody can recompute.
run "In Progress + v4 PASS -> invalid (unknown version)" "In Progress" \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v4"}' false verdict_unknown_version

# ---------------------------------------------------------------------------
# v3: v2 plus rp=<review perspective id>. Accepted wherever v2 is; rp= is a defined
# field (exactly one, [a-z0-9][a-z0-9-]{0,39} or the reserved skip), not an
# ignorable trailing key. Whether it is the CURRENT perspective is not decided here.
# ---------------------------------------------------------------------------
run "Ready + v3 PASS with rp -> valid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=sh-3f9a2c1e"}' true
run "In Progress + v3 PASS with rp -> valid" "In Progress" \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=sh-3f9a2c1e"}' true
run "Ready + v3 worthiness-skip line -> valid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=skip"}' true
run "Ready + v3 with rp and another trailing key -> valid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3 note=x rp=sh-1"}' true
run "Ready + v3 without rp -> invalid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3"}' false verdict_perspective_malformed
run "In Progress + v3 without rp -> invalid" "In Progress" \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3"}' false verdict_perspective_malformed
run "Ready + v3 with two rp -> invalid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=sh-1 rp=sh-2"}' false verdict_perspective_malformed
run "Ready + v3 with upper-case rp -> invalid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=SH-1"}' false verdict_perspective_malformed
run "Ready + v3 with empty rp -> invalid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp="}' false verdict_format
run "Ready + v3 with 41-char rp -> invalid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}' false verdict_perspective_malformed
run "Ready + v3 NEEDS_REFINEMENT -> invalid on verdict_not_pass" Ready \
  '{"qualityVerdict":"NEEDS_REFINEMENT hash=abc12345 @2026-12-10T10:42:00Z v3 rp=sh-1"}' false verdict_not_pass
# A newline inside the line must still produce a decision (never silent output).
run "Ready + v3 with a newline before rp -> valid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3\nrp=sh-1"}' true
run "Ready + v3 with a newline and no rp -> invalid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-12-10T10:42:00Z v3\nnote=x"}' false verdict_perspective_malformed
# Under v2, rp= is just an unknown trailing key and is ignored.
run "Ready + v2 with a malformed rp key -> valid (ignored under v2)" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v2 rp=SH"}' true
run "In Progress + v0 PASS -> invalid (unknown version)" "In Progress" \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v0"}' false verdict_unknown_version
run "In Progress + v11 PASS -> invalid (not v1, despite the prefix)" "In Progress" \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v11"}' false verdict_unknown_version
run "In Progress + v2 with trailing key -> valid" "In Progress" \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v2 newkey=foo"}' true
# The version is read from its position in the line, not by searching for "v2"
# anywhere in it: a trailing key whose VALUE is v2 must not promote a v1 verdict.
run "Ready + v1 PASS with a trailing key=v2 -> still invalid" Ready \
  '{"qualityVerdict":"PASS hash=abc12345 @2026-06-10T10:42:00Z v1 rubric=v2"}' false verdict_stale_format

# ---------------------------------------------------------------------------
# In Progress: executor + working directory
# ---------------------------------------------------------------------------
run "In Progress + baseline -> valid" "In Progress" '{}' true
run "In Progress + no executor -> invalid" "In Progress" '{"executor":null}' false required_set
# An empty Working Directory means "can run anywhere" (6.0.0), so it is valid for ai.
run "In Progress + ai executor w/o WD -> valid" "In Progress" '{"workingDirectory":""}' true
run "In Progress + human executor w/o WD -> valid" "In Progress" '{"executor":"human","workingDirectory":""}' true
run "In Progress + unknown executor -> invalid" "In Progress" '{"executor":"robot"}' false unknown_value
run "In Progress + runtime name typo -> invalid" "In Progress" '{"executor":"Cowork"}' false unknown_value

# ---------------------------------------------------------------------------
# Executor values: ai / human, legacy runtime names read as ai
# ---------------------------------------------------------------------------
for legacy in cli claude-code claude-desktop cowork; do
  run "In Progress + legacy executor $legacy -> valid (legacy warning)" "In Progress" \
    "{\"executor\":\"$legacy\"}" true legacy_value warnings
  run "Done + legacy executor $legacy + empty output (new task) -> invalid" Done \
    "{\"executor\":\"$legacy\",\"agentOutput\":\"\"}" false required_for_ai_done
done
absent "In Progress + ai executor -> no legacy warning" "In Progress" '{}' legacy_value
absent "In Progress + human executor -> no legacy warning" "In Progress" '{"executor":"human"}' legacy_value
run "In Progress + ai with WD, no branch -> branch warning" "In Progress" '{}' true recommended warnings
absent "In Progress + ai without WD -> no branch warning" "In Progress" '{"workingDirectory":""}' recommended
run "Ready + ai code task w/o WD -> WD warning" Ready '{"workingDirectory":""}' true recommended_code_task warnings
absent "Ready + human code task w/o WD -> no WD warning" Ready '{"executor":"human","workingDirectory":""}' recommended_code_task

# ---------------------------------------------------------------------------
# Done: Agent Output (with createdAt grandfathering)
# ---------------------------------------------------------------------------
run "Done + AI executor + empty output (new task) -> invalid" Done \
  '{"agentOutput":"","createdAt":"2026-05-01T00:00:00.000Z"}' false required_for_ai_done
run "Done + AI executor + empty output (legacy task) -> valid (warning)" Done \
  '{"agentOutput":"","createdAt":"2026-01-01T00:00:00.000Z"}' true legacy_recommended warnings
run "Done + AI executor + output present -> valid" Done '{"agentOutput":"done, tests pass"}' true
run "Done + human executor + empty output -> valid" Done '{"executor":"human","agentOutput":""}' true

# ---------------------------------------------------------------------------
# Hierarchy + assignee
# ---------------------------------------------------------------------------
run "Ready + subtask that has children -> invalid" Ready \
  '{"parentTaskId":"abc","hasChildren":true}' false hierarchy_2level
run "Ready + multiple assignees -> warning" Ready '{"assigneeCount":2}' true single_assignee warnings

echo "---- $PASS passed, $FAIL failed ----"
[ "$FAIL" -eq 0 ]
