#!/usr/bin/env bash
# run-init-db.sh — tests for the Group Anchor migration in turso-provider init-db.sh.
#
# init-db.sh is copied next to a fake turso-exec.sh that answers like the Turso
# /v2/pipeline API (HTTP 200 with per-statement "ok" or "error" results) from a local
# SQLite file, so the migration runs without a Turso account. FAKE_FAIL (a regex)
# makes matching statements return a statement error inside the 200 response. FAKE_SHORT
# (a regex) makes a matching SELECT-based statement act on one row only, standing in
# for rows written while the copy ran. FAKE_FK=1 turns foreign keys on for each connection.
# FAKE_AFTER (a regex) runs FAKE_AFTER_SQL right after a matching statement, standing in for
# another session's write.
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
db = sqlite3.connect(os.environ["FAKE_DB"], isolation_level=None)  # autocommit; BEGIN/ROLLBACK as sent
if os.environ.get("FAKE_FK"):
    db.execute("PRAGMA foreign_keys=ON")
fail = os.environ.get("FAKE_FAIL")
short = os.environ.get("FAKE_SHORT")
results = []
for sql in sys.argv[1:]:
    if short and re.search(short, sql):
        sql = sql + " LIMIT 1"
    after = os.environ.get("FAKE_AFTER")
    if fail and re.search(fail, sql):
        results.append({"type": "error", "error": {"message": "SQLite error: injected"}})
        continue
    try:
        cur = db.execute(sql)
        rows = [[{"type": "text", "value": str(v)} for v in r] for r in cur.fetchall()]
        if after and re.search(after, sql):
            db.execute(os.environ["FAKE_AFTER_SQL"])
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

# --- Executor values (waggle 6.0.0) ---------------------------------------------------
# A database created by the pre-6.0.0 init-db.sh has a CHECK that rejects 'ai'.
sq(){ python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);r=c.execute(sys.argv[2]).fetchall();c.commit();print('\n'.join('|'.join('' if v is None else str(v) for v in row) for row in r))" "$1" "$2" 2>&1; }
accepts(){ python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(\"INSERT INTO tasks(id,title,executor) VALUES(?,?,?)\",(sys.argv[2],'t',sys.argv[2]));c.commit()" "$1" "$2" 2>/dev/null; }
pre6_db(){ python3 - "$1" <<'PYX'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.executescript("""
CREATE TABLE tasks (
  id TEXT PRIMARY KEY, title TEXT NOT NULL, status TEXT, priority TEXT,
  executor TEXT CHECK(executor IN ('claude-desktop','cli','cowork','human')),
  working_directory TEXT DEFAULT '', parent_task_id TEXT REFERENCES tasks(id), sprint_id TEXT,
  attachments TEXT DEFAULT '[]', start_date TEXT, group_anchor_id TEXT REFERENCES tasks(id));
CREATE TABLE task_dependencies (task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  blocked_by_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE, PRIMARY KEY (task_id, blocked_by_id));
INSERT INTO tasks(id,title,executor,working_directory) VALUES ('a','A','cli','/w/a'),('b','B','human',''),('c','C','cowork','');
INSERT INTO tasks(id,title,parent_task_id) VALUES ('d','D','a');
INSERT INTO task_dependencies VALUES ('b','a');
""")
c.commit()
PYX
}
ROWS="SELECT id,title,executor,working_directory,parent_task_id FROM tasks ORDER BY id"
# migrated <name> <db> <rows-before>: rows kept, ai accepted, no tasks_v6 left.
migrated(){
  if [ "$(sq "$2" "$ROWS")" != "$3" ]; then no "$1" "rows changed: $(sq "$2" "$ROWS")"; return; fi
  if ! accepts "$2" ai; then no "$1" "ai rejected"; return; fi
  if [ "$(sq "$2" "SELECT COUNT(*) FROM sqlite_master WHERE name='tasks_v6'")" != 0 ]; then no "$1" "tasks_v6 left"; return; fi
  ok "$1"
}
# unchanged <name> <db> <rows-before>: old table and rows as they were, no tasks_v6 left.
unchanged(){
  if [ "$(sq "$2" "$ROWS")" != "$3" ]; then no "$1" "rows changed: $(sq "$2" "$ROWS")"; return; fi
  if accepts "$2" ai; then no "$1" "ai accepted, so the table was replaced"; return; fi
  if [ "$(sq "$2" "SELECT COUNT(*) FROM sqlite_master WHERE name='tasks_v6'")" != 0 ]; then no "$1" "tasks_v6 left"; return; fi
  ok "$1"
}

pre6_db "$WORK/e1.db"; before="$(sq "$WORK/e1.db" "$ROWS")"
accepts "$WORK/e1.db" ai && no "pre-6.0.0 fixture rejects ai" "accepted" || ok "pre-6.0.0 fixture rejects ai"
init "$WORK/e1.db" && migrated "pre-6.0.0 database -> rebuilt, rows kept, ai accepted" "$WORK/e1.db" "$before" \
  || no "pre-6.0.0 database -> rebuilt, rows kept, ai accepted" "init failed"
[ "$(sq "$WORK/e1.db" "SELECT * FROM task_dependencies")" = "b|a" ] && ok "dependencies survive" || no "dependencies survive" "$(sq "$WORK/e1.db" "SELECT * FROM task_dependencies")"
[ "$(sq "$WORK/e1.db" "SELECT COUNT(*) FROM sqlite_master WHERE type='index' AND name='idx_tasks_executor'")" = 1 ] && ok "indexes recreated" || no "indexes recreated" "missing"
accepts "$WORK/e1.db" robot && no "rebuilt database rejects robot" "accepted" || ok "rebuilt database rejects robot"
sql1="$(sq "$WORK/e1.db" "SELECT sql FROM sqlite_master WHERE name='tasks'")"
init "$WORK/e1.db" && [ "$(sq "$WORK/e1.db" "SELECT sql FROM sqlite_master WHERE name='tasks'")" = "$sql1" ] \
  && ok "re-run -> schema unchanged" || no "re-run -> schema unchanged" "changed or failed"

pre6_db "$WORK/e2.db"; before="$(sq "$WORK/e2.db" "$ROWS")"
init "$WORK/e2.db" "INSERT INTO tasks_v6" && no "copy fails -> init fails" "exit 0" || unchanged "copy fails -> init fails, nothing changed" "$WORK/e2.db" "$before"

pre6_db "$WORK/e2s.db"; before="$(sq "$WORK/e2s.db" "$ROWS")"
FAKE_DB="$WORK/e2s.db" FAKE_SHORT="^INSERT INTO tasks_v6 SELECT" bash "$WORK/init-db.sh" >/dev/null 2>&1 \
  && no "copy misses rows -> init fails" "exit 0" || unchanged "copy misses rows -> init fails, nothing changed" "$WORK/e2s.db" "$before"

pre6_db "$WORK/e3.db"; before="$(sq "$WORK/e3.db" "$ROWS")"
init "$WORK/e3.db" "^DROP TABLE tasks$" && no "drop fails -> init fails" "exit 0" || unchanged "drop fails -> init fails, nothing changed" "$WORK/e3.db" "$before"

pre6_db "$WORK/e4.db"; before="$(sq "$WORK/e4.db" "$ROWS")"
if init "$WORK/e4.db" "RENAME TO tasks$"; then
  no "rename fails -> init fails" "exit 0"
else
  [ "$(sq "$WORK/e4.db" "SELECT COUNT(*) FROM tasks_v6")" = 4 ] && ok "rename fails -> rows kept in tasks_v6" || no "rename fails -> rows kept in tasks_v6" "$(sq "$WORK/e4.db" "SELECT COUNT(*) FROM tasks_v6")"
  init "$WORK/e4.db" && migrated "next run finishes the rename" "$WORK/e4.db" "$before" || no "next run finishes the rename" "init failed"
fi

python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(\"CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, sprint_id TEXT, parent_task_id TEXT, attachments TEXT, start_date TEXT, group_anchor_id TEXT, executor TEXT CHECK(executor IN ('cli','human','robot')))\");c.execute(\"INSERT INTO tasks(id,title,executor) VALUES('r','R','robot')\");c.commit()" "$WORK/e5.db"
init "$WORK/e5.db" && no "custom Executor check -> init fails" "exit 0" \
  || { [ "$(sq "$WORK/e5.db" "SELECT id,executor FROM tasks")" = "r|robot" ] && ok "custom Executor check -> init fails, table untouched" || no "custom Executor check -> init fails, table untouched" "changed"; }

# A trigger waggle did not create would be lost by the rebuild: stop instead.
pre6_db "$WORK/e6.db"; sq "$WORK/e6.db" "CREATE TRIGGER tasks_audit AFTER UPDATE ON tasks BEGIN SELECT 1; END" >/dev/null
before="$(sq "$WORK/e6.db" "$ROWS")"
init "$WORK/e6.db" && no "custom trigger -> init fails" "exit 0" || unchanged "custom trigger -> init fails, nothing changed" "$WORK/e6.db" "$before"
[ "$(sq "$WORK/e6.db" "SELECT COUNT(*) FROM sqlite_master WHERE type='trigger'")" = 1 ] && ok "custom trigger -> trigger kept" || no "custom trigger -> trigger kept" "dropped"

pre6_db "$WORK/e9.db"; sq "$WORK/e9.db" "CREATE VIEW ready AS SELECT id FROM tasks" >/dev/null
before="$(sq "$WORK/e9.db" "$ROWS")"
init "$WORK/e9.db" && no "view on tasks -> init fails" "exit 0" || unchanged "view on tasks -> init fails, nothing changed" "$WORK/e9.db" "$before"

# A held lock also keeps the interrupted-rebuild recovery from running alongside another run.
pre6_db "$WORK/e10.db"; sq "$WORK/e10.db" "ALTER TABLE tasks RENAME TO tasks_v6" >/dev/null; sq "$WORK/e10.db" "CREATE TABLE waggle_migration_lock (id INTEGER)" >/dev/null
init "$WORK/e10.db" && no "lock held -> recovery waits" "exit 0" \
  || { [ "$(sq "$WORK/e10.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='tasks'")" = 0 ] && ok "lock held -> recovery waits" || no "lock held -> recovery waits" "tasks created or renamed"; }
[ "$(sq "$WORK/e1.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='waggle_migration_lock'")" = 0 ] && [ "$(sq "$WORK/fresh.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='waggle_migration_lock'")" = 0 ] && ok "no lock left after plain runs" || no "no lock left after plain runs" "lock left"

# A recovery probe that errors stops init before it creates an empty tasks table over the copy.
pre6_db "$WORK/e11.db"; sq "$WORK/e11.db" "ALTER TABLE tasks RENAME TO tasks_v6" >/dev/null
init "$WORK/e11.db" "name='tasks_v6'" && no "recovery probe fails -> init fails" "exit 0" \
  || { [ "$(sq "$WORK/e11.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='tasks'")" = 0 ] && ok "recovery probe fails -> init fails, no empty tasks created" || no "recovery probe fails -> init fails, no empty tasks created" "tasks created"; }
init "$WORK/e11.db" && [ "$(sq "$WORK/e11.db" "SELECT COUNT(*) FROM tasks")" = 4 ] && ok "recovery probe fails -> next run recovers the rows" || no "recovery probe fails -> next run recovers the rows" "$(sq "$WORK/e11.db" "SELECT COUNT(*) FROM tasks")"

# Foreign keys on and foreign_keys=OFF failing: the DROP cascades into task_dependencies,
# and the saved rows are put back.
pre6_db "$WORK/e12.db"; sq "$WORK/e12.db" "DELETE FROM tasks WHERE id='d'" >/dev/null  # no parent row, so the DROP is not stopped by it
FAKE_DB="$WORK/e12.db" FAKE_FK=1 FAKE_FAIL="^PRAGMA foreign_keys=OFF" bash "$WORK/init-db.sh" >/dev/null 2>&1
[ "$(sq "$WORK/e12.db" "SELECT * FROM task_dependencies")" = "b|a" ] && ok "cascade from the DROP -> dependencies restored" || no "cascade from the DROP -> dependencies restored" "$(sq "$WORK/e12.db" "SELECT * FROM task_dependencies")"
[ "$(sq "$WORK/e1.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='waggle_deps_backup'")" = 0 ] && ok "no dependency backup left after a migration" || no "no dependency backup left after a migration" "still there"
[ "$(sq "$WORK/e12.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='waggle_deps_backup'")" = 0 ] && ok "dependency backup removed" || no "dependency backup removed" "still there"

# The restore fails after a cascading DROP: the backup is kept, and the next run puts the rows back.
pre6_db "$WORK/e13.db"; sq "$WORK/e13.db" "DELETE FROM tasks WHERE id='d'" >/dev/null
FAKE_DB="$WORK/e13.db" FAKE_FK=1 FAKE_FAIL="^PRAGMA foreign_keys=OFF|^INSERT OR IGNORE INTO task_dependencies" bash "$WORK/init-db.sh" >/dev/null 2>&1
[ "$(sq "$WORK/e13.db" "SELECT * FROM waggle_deps_backup")" = "b|a" ] && ok "restore fails -> backup kept" || no "restore fails -> backup kept" "$(sq "$WORK/e13.db" "SELECT * FROM waggle_deps_backup")"
init "$WORK/e13.db"
[ "$(sq "$WORK/e13.db" "SELECT * FROM task_dependencies")" = "b|a" ] && [ "$(sq "$WORK/e13.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='waggle_deps_backup'")" = 0 ] \
  && ok "restore fails -> next run restores and drops the backup" || no "restore fails -> next run restores and drops the backup" "$(sq "$WORK/e13.db" "SELECT * FROM task_dependencies")"

# Another session edits a task after the copy: the swap is refused, the edit is kept.
pre6_db "$WORK/e14.db"
FAKE_DB="$WORK/e14.db" FAKE_AFTER="^INSERT INTO tasks_v6 SELECT" FAKE_AFTER_SQL="UPDATE tasks SET title='edited' WHERE id='a'" bash "$WORK/init-db.sh" >/dev/null 2>&1 \
  && no "edit during copy -> init fails" "exit 0" \
  || { [ "$(sq "$WORK/e14.db" "SELECT title FROM tasks WHERE id='a'")" = edited ] && [ "$(sq "$WORK/e14.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='tasks_v6'")" = 0 ] \
       && ok "edit during copy -> init fails, edit kept" || no "edit during copy -> init fails, edit kept" "$(sq "$WORK/e14.db" "SELECT title FROM tasks WHERE id='a'")"; }

# Executor checks written another way: found despite spacing, and never a success while 'ai' is rejected.
python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(\"CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, sprint_id TEXT, parent_task_id TEXT, attachments TEXT, start_date TEXT, group_anchor_id TEXT, executor TEXT CHECK (executor IN ('cli','human')))\");c.commit()" "$WORK/e15.db"
FAKE_DB="$WORK/e15.db" bash "$WORK/init-db.sh" >/dev/null 2>"$WORK/err15" && no "spaced custom check -> init fails" "exit 0" \
  || { grep -q "not the one waggle created" "$WORK/err15" && ok "spaced custom check -> init fails, found as a custom check" || no "spaced custom check -> init fails, found as a custom check" "$(cat "$WORK/err15")"; }
python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(\"CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, sprint_id TEXT, parent_task_id TEXT, attachments TEXT, start_date TEXT, group_anchor_id TEXT, executor TEXT CHECK(executor = 'cli' OR executor = 'human'))\");c.commit()" "$WORK/e16.db"
init "$WORK/e16.db" && no "check without IN that rejects ai -> init fails" "exit 0" \
  || { [ "$(sq "$WORK/e16.db" "SELECT COUNT(*) FROM tasks")" = 0 ] && ok "check without IN that rejects ai -> init fails, probe rolled back" || no "check without IN that rejects ai -> init fails, probe rolled back" "row left"; }

# Another run holds the migration lock: this run changes nothing and says so.
pre6_db "$WORK/e7.db"; sq "$WORK/e7.db" "CREATE TABLE waggle_migration_lock (id INTEGER)" >/dev/null
before="$(sq "$WORK/e7.db" "$ROWS")"
init "$WORK/e7.db" && no "lock held -> init fails" "exit 0" || unchanged "lock held -> init fails, nothing changed" "$WORK/e7.db" "$before"
# A finished migration releases the lock.
[ "$(sq "$WORK/e1.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='waggle_migration_lock'")" = 0 ] && ok "lock released after migration" || no "lock released after migration" "still there"
pre6_db "$WORK/e8.db"; init "$WORK/e8.db" "INSERT INTO tasks_v6"
[ "$(sq "$WORK/e8.db" "SELECT COUNT(*) FROM sqlite_master WHERE name='waggle_migration_lock'")" = 0 ] && ok "lock released after a failed copy" || no "lock released after a failed copy" "still there"

echo "---"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
