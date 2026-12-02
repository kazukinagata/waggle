#!/usr/bin/env bash
# run-init-db.sh — tests for the Group Anchor migration in turso-provider init-db.sh.
#
# init-db.sh is copied next to a fake turso-exec.sh that answers like the Turso
# /v2/pipeline API (HTTP 200 with per-statement "ok" or "error" results) from a local
# SQLite file, so the migration runs without a Turso account. FAKE_FAIL (a regex)
# makes matching statements return a statement error inside the 200 response.
#
# Requires bash, jq, python3. Exit 0 only if every case passes.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/../skills/turso-provider/scripts/init-db.sh"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cp "$SRC" "$WORK/init-db.sh"
cat > "$WORK/turso-exec.sh" <<'PY'
#!/usr/bin/env python3
import json, os, re, sqlite3, sys
db = sqlite3.connect(os.environ["FAKE_DB"])
fail = os.environ.get("FAKE_FAIL")
results = []
for sql in sys.argv[1:]:
    if fail and re.search(fail, sql):
        results.append({"type": "error", "error": {"message": "SQLite error: injected"}})
        continue
    try:
        cur = db.execute(sql)
        rows = [[{"type": "text", "value": str(v)} for v in r] for r in cur.fetchall()]
        db.commit()
        results.append({"type": "ok", "response": {"type": "execute", "result": {"cols": [], "rows": rows}}})
    except Exception as e:
        results.append({"type": "error", "error": {"message": str(e)}})
results.append({"type": "ok", "response": {"type": "close"}})
print(json.dumps({"results": results}))
PY
chmod +x "$WORK/turso-exec.sh"

PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }
col(){ python3 -c "import sqlite3,sys;print(sqlite3.connect(sys.argv[1]).execute(\"SELECT COUNT(*) FROM pragma_table_info('tasks') WHERE name='group_anchor_id'\").fetchone()[0])" "$1"; }
init(){ FAKE_DB="$1" FAKE_FAIL="${2:-}" bash "$WORK/init-db.sh" >/dev/null 2>&1; }
old_db(){ python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute('CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, executor TEXT, sprint_id TEXT, parent_task_id TEXT, attachments TEXT, start_date TEXT)');c.execute(\"INSERT INTO tasks (id,title) VALUES ('a','x')\");c.commit()" "$1"; }

# expect <name> <exit:0|nonzero> <db> [fail-regex] [expected-col]
expect() {
  init "$3" "${4:-}"; local rc=$?
  if [ "$2" = 0 ] && [ $rc -ne 0 ]; then no "$1" "exit $rc"; return; fi
  if [ "$2" != 0 ] && [ $rc -eq 0 ]; then no "$1" "exit 0, expected failure"; return; fi
  if [ -n "${5:-}" ] && [ "$(col "$3")" != "$5" ]; then no "$1" "column count $(col "$3") expected $5"; return; fi
  ok "$1"
}

expect "fresh database -> column present"           0       "$WORK/fresh.db" "" 1
expect "re-run -> no-op"                            0       "$WORK/fresh.db" "" 1
old_db "$WORK/old.db"
expect "pre-v2.5.0 database -> column added"        0       "$WORK/old.db"   "" 1
old_db "$WORK/alter-fails.db"
expect "ALTER returns a statement error -> fails"    nonzero "$WORK/alter-fails.db" "ADD COLUMN group_anchor_id" 0
old_db "$WORK/probe-fails.db"
expect "column probe returns a statement error -> fails" nonzero "$WORK/probe-fails.db" "name='group_anchor_id'"
expect "index creation returns a statement error -> fails" nonzero "$WORK/fresh.db" "idx_tasks_group_anchor"

echo "---"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
