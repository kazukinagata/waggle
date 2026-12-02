#!/usr/bin/env bash
# run-group-anchor.sh — tests for the SQLite Group Anchor column and guarded writes.
#
# 1. init-db.sh adds group_anchor_id to a fresh database, to a database created
#    before v2.5.0, and is a no-op when re-run.
# 2. The guarded UPDATE statements documented in sqlite-provider/SKILL.md
#    ("Writing Group Anchor and Parent Task") write only when the shape is valid.
#    The statements are read from SKILL.md, so the test fails if the document drifts.
#
# Requires bash, sqlite3, python3. Exit 0 only if every case passes.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SKILL="$HERE/../skills/sqlite-provider"
INIT="$SKILL/scripts/init-db.sh"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }
col(){ sqlite3 "$1" "SELECT COUNT(*) FROM pragma_table_info('tasks') WHERE name='group_anchor_id';"; }

# --- migration -----------------------------------------------------------------
bash "$INIT" "$WORK/fresh.db" >/dev/null && [ "$(col "$WORK/fresh.db")" = 1 ] \
  && ok "fresh database has group_anchor_id" || no "fresh database has group_anchor_id" "col=$(col "$WORK/fresh.db")"
bash "$INIT" "$WORK/fresh.db" >/dev/null && [ "$(col "$WORK/fresh.db")" = 1 ] \
  && ok "re-run is a no-op" || no "re-run is a no-op" "init failed on re-run"
sqlite3 "$WORK/old.db" "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, executor TEXT, sprint_id TEXT, parent_task_id TEXT);"
sqlite3 "$WORK/old.db" "INSERT INTO tasks (id, title) VALUES ('a', 'x');"
if bash "$INIT" "$WORK/old.db" >/dev/null && [ "$(col "$WORK/old.db")" = 1 ] \
   && [ "$(sqlite3 "$WORK/old.db" "SELECT COUNT(*) FROM tasks WHERE id='a' AND group_anchor_id IS NULL;")" = 1 ]; then
  ok "pre-v2.5.0 database gains the column and keeps its rows"
else
  no "pre-v2.5.0 database gains the column and keeps its rows" "col=$(col "$WORK/old.db")"
fi

# --- guarded writes --------------------------------------------------------------
# Extract the two statements from SKILL.md.
extract() {
  python3 - "$SKILL/SKILL.md" "$1" <<'PY'
import re, sys
src = open(sys.argv[1]).read()
m = re.search(r'sqlite3 "<dbPath>" "(UPDATE tasks SET ' + re.escape(sys.argv[2]) + r" = '<[a-z_]+>'.*?RETURNING id;)\"", src, re.S)
print(m.group(1) if m else "")
PY
}
SET_SQL="$(extract group_anchor_id)"; PARENT_SQL="$(extract parent_task_id)"
[ -n "$SET_SQL" ] && ok "SKILL.md documents the guarded Group Anchor write" || no "SKILL.md documents the guarded Group Anchor write" "not found"
[ -n "$PARENT_SQL" ] && ok "SKILL.md documents the guarded Parent Task write" || no "SKILL.md documents the guarded Parent Task write" "not found"

# fixture <name> <setup-sql>: fresh db with tasks A B T P, then the setup statement.
fixture() {
  rm -f "$WORK/g.db"; bash "$INIT" "$WORK/g.db" >/dev/null
  for t in A B T P; do sqlite3 "$WORK/g.db" "INSERT INTO tasks (id, title) VALUES ('$t', '$t');"; done
  [ -n "$1" ] && sqlite3 "$WORK/g.db" "$1" >/dev/null
  return 0
}
fill() { local s="$1"; shift; while [ $# -gt 0 ]; do s="${s//<$1>/$2}"; shift 2; done; printf %s "$s"; }
# expect <name> <setup> <sql> <expected-output>
expect() {
  fixture "$2"; local out; out="$(sqlite3 "$WORK/g.db" "$3")"
  [ "$out" = "$4" ] && ok "$1" || no "$1" "got '$out' expected '$4'"
}
SET_TA="$(fill "$SET_SQL" task_id T anchor_id A)"
expect "join a group -> written"            ""                                                   "$SET_TA" "T"
expect "self reference -> not written"      ""                                                   "$(fill "$SET_SQL" task_id T anchor_id T)" ""
expect "chain -> not written"               "UPDATE tasks SET group_anchor_id='B' WHERE id='A';" "$SET_TA" ""
expect "task is an anchor -> not written"   "UPDATE tasks SET group_anchor_id='T' WHERE id='B';" "$SET_TA" ""
expect "task is a subtask -> not written"   "UPDATE tasks SET parent_task_id='P' WHERE id='T';"  "$SET_TA" ""
expect "anchor is a subtask -> not written" "UPDATE tasks SET parent_task_id='P' WHERE id='A';"  "$SET_TA" ""
expect "newly chosen Cancelled anchor -> not written" "UPDATE tasks SET status='Cancelled' WHERE id='A';" "$SET_TA" ""
expect "re-submitting a link to an anchor that became Cancelled -> written" \
  "UPDATE tasks SET status='Cancelled', group_anchor_id=NULL WHERE id='A'; UPDATE tasks SET group_anchor_id='A' WHERE id='T';" "$SET_TA" "T"
expect "anchor missing -> not written"      ""                                                   "$(fill "$SET_SQL" task_id T anchor_id Z)" ""
# Two writers that both validated A and B as ungrouped: the second must lose.
expect "second of two crossing writes -> not written" \
  "$(fill "$SET_SQL" task_id A anchor_id B)" "$(fill "$SET_SQL" task_id B anchor_id A)" ""
PARENT_TP="$(fill "$PARENT_SQL" task_id T parent_id P)"
expect "set parent on an ungrouped task -> written" ""                                                   "$PARENT_TP" "T"
expect "set parent on an anchor -> not written"     "UPDATE tasks SET group_anchor_id='T' WHERE id='B';" "$PARENT_TP" ""
expect "set parent on a member -> not written"      "UPDATE tasks SET group_anchor_id='A' WHERE id='T';" "$PARENT_TP" ""

echo "---"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
