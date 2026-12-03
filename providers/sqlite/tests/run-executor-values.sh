#!/usr/bin/env bash
# run-executor-values.sh — tests for the Executor values migration in init-db.sh
# (waggle 6.0.0: Executor is ai / human; the old runtime names stay readable).
#
# 1. A fresh database accepts ai and human (and the legacy values) and rejects others.
# 2. A database created by the pre-6.0.0 init-db.sh is rebuilt: every row, value,
#    relation and dependency survives, and 'ai' becomes writable.
# 3. Re-running is a no-op.
# 4. A tasks table whose Executor check waggle did not write is left untouched and
#    init-db.sh fails with a message, instead of guessing.
# 5. A table with no Executor check is left alone.
# 6. A failure inside the rebuild leaves the old table and its rows in place.
# 7. A table with a trigger or index waggle did not create is not rebuilt (it would be lost).
# 8. Nor is one that a view reads (the rename would fail).
# 9. A tasks table whose stored CREATE quotes its name (it was renamed once) is rebuilt.
# 10. An Executor check written another way is found, and init never reports success while 'ai' is rejected.
# 11. A table already named like the staging table is left alone.
#
# Requires bash, sqlite3. Exit 0 only if every case passes.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
INIT="$HERE/../skills/sqlite-provider/scripts/init-db.sh"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }
q(){ sqlite3 "$1" "$2" 2>&1; }
accepts(){ sqlite3 "$1" "INSERT INTO tasks(id,title,executor) VALUES('$2','t','$2');" 2>/dev/null; }

# --- 1. fresh database ------------------------------------------------------------
bash "$INIT" "$WORK/fresh.db" >/dev/null || no "fresh init" "failed"
for v in ai human cli claude-code claude-desktop cowork; do
  accepts "$WORK/fresh.db" "$v" && ok "fresh database accepts $v" || no "fresh database accepts $v" "rejected"
done
accepts "$WORK/fresh.db" robot && no "fresh database rejects robot" "accepted" || ok "fresh database rejects robot"

# --- 2. database from the pre-6.0.0 schema -------------------------------------------
# The old CHECK, written exactly as the old init-db.sh wrote it, plus a column added
# later by ALTER (so column order differs from the CREATE statement in init-db.sh).
OLD="$WORK/old.db"
sqlite3 "$OLD" <<'SQL'
CREATE TABLE tasks (
  id TEXT PRIMARY KEY DEFAULT (lower(hex(randomblob(16)))),
  title TEXT NOT NULL,
  status TEXT DEFAULT 'Backlog',
  priority TEXT,
  executor TEXT CHECK(executor IN ('claude-desktop','cli','cowork','human')),
  working_directory TEXT DEFAULT '',
  parent_task_id TEXT REFERENCES tasks(id),
  sprint_id TEXT
);
CREATE TABLE task_dependencies (
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  blocked_by_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  PRIMARY KEY (task_id, blocked_by_id)
);
ALTER TABLE tasks ADD COLUMN branch TEXT DEFAULT '';
INSERT INTO tasks(id,title,executor,working_directory) VALUES ('a','A','cli','/w/a'),('b','B','human',''),('c','C','cowork','');
INSERT INTO tasks(id,title,parent_task_id,branch) VALUES ('d','D','a','feat');
INSERT INTO task_dependencies VALUES ('b','a');
SQL
before="$(q "$OLD" "SELECT id,title,executor,working_directory,parent_task_id,branch FROM tasks ORDER BY id;")"
accepts "$OLD" ai && no "old database rejects ai before migration (fixture check)" "accepted" || ok "old database rejects ai before migration (fixture check)"
bash "$INIT" "$OLD" >/dev/null 2>"$WORK/err" && ok "old database migrates" || no "old database migrates" "$(cat "$WORK/err")"
after="$(q "$OLD" "SELECT id,title,executor,working_directory,parent_task_id,branch FROM tasks ORDER BY id;")"
[ "$before" = "$after" ] && ok "every row and value survives" || no "every row and value survives" "before=[$before] after=[$after]"
[ "$(q "$OLD" "SELECT * FROM task_dependencies;")" = "b|a" ] && ok "dependencies survive" || no "dependencies survive" "$(q "$OLD" "SELECT * FROM task_dependencies;")"
accepts "$OLD" ai && ok "migrated database accepts ai" || no "migrated database accepts ai" "rejected"
accepts "$OLD" robot && no "migrated database rejects robot" "accepted" || ok "migrated database rejects robot"
[ "$(q "$OLD" "SELECT COUNT(*) FROM sqlite_master WHERE name='waggle_tasks_rebuild';")" = 0 ] && ok "no leftover staging table" || no "no leftover staging table" "present"
[ "$(q "$OLD" "SELECT COUNT(*) FROM sqlite_master WHERE type='index' AND name='idx_tasks_executor';")" = 1 ] && ok "indexes recreated" || no "indexes recreated" "missing"

# --- 3. re-run is a no-op ---------------------------------------------------------
sql1="$(q "$OLD" "SELECT sql FROM sqlite_master WHERE name='tasks';")"
bash "$INIT" "$OLD" >/dev/null 2>&1 || no "re-run succeeds" "failed"
[ "$(q "$OLD" "SELECT sql FROM sqlite_master WHERE name='tasks';")" = "$sql1" ] && ok "re-run leaves the schema alone" || no "re-run leaves the schema alone" "changed"

# --- 4. a check waggle did not write ------------------------------------------------
CUS="$WORK/custom.db"
sqlite3 "$CUS" "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, sprint_id TEXT, parent_task_id TEXT, executor TEXT CHECK(executor IN ('cli','human','robot'))); INSERT INTO tasks(id,title,executor) VALUES('r','R','robot');"
if bash "$INIT" "$CUS" >/dev/null 2>"$WORK/err"; then
  no "custom check -> init fails" "init succeeded"
else
  grep -q "not the one waggle created" "$WORK/err" && ok "custom check -> init fails with a message" || no "custom check -> init fails with a message" "$(cat "$WORK/err")"
fi
# Earlier column migrations may still add columns; the Executor check and the rows must not change.
[ "$(q "$CUS" "SELECT instr(sql, 'CHECK(executor IN (''cli'',''human'',''robot''))') > 0 FROM sqlite_master WHERE name='tasks';")" = 1 ] \
  && [ "$(q "$CUS" "SELECT COUNT(*) FROM sqlite_master WHERE name='waggle_tasks_rebuild';")" = 0 ] \
  && [ "$(q "$CUS" "SELECT id,executor FROM tasks;")" = "r|robot" ] \
  && ok "custom check -> check and rows untouched" || no "custom check -> check and rows untouched" "$(q "$CUS" "SELECT sql FROM sqlite_master WHERE name='tasks';")"

# --- 5. a table with no Executor check is left alone ------------------------------------
NOC="$WORK/nocheck.db"
sqlite3 "$NOC" "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, executor TEXT, sprint_id TEXT, parent_task_id TEXT);"
bash "$INIT" "$NOC" >/dev/null 2>"$WORK/err" && ok "no Executor check -> init succeeds" || no "no Executor check -> init succeeds" "$(cat "$WORK/err")"
accepts "$NOC" ai && ok "no Executor check -> accepts ai" || no "no Executor check -> accepts ai" "rejected"

# --- 6. a failure inside the rebuild leaves the old table as it was ---------------------
# A row that slipped past the old check (written with ignore_check_constraints) makes the
# copy into the staging table fail. The statements after it must not run (in particular
# DROP TABLE tasks), and the transaction must roll back.
BRK="$WORK/broken.db"
sqlite3 "$BRK" "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT NOT NULL, status TEXT, priority TEXT, executor TEXT CHECK(executor IN ('claude-desktop','cli','cowork','human')), sprint_id TEXT); INSERT INTO tasks(id,title,executor) VALUES ('a','A','cli'); PRAGMA ignore_check_constraints=ON; INSERT INTO tasks(id,title,executor) VALUES ('b','B','robot');"
if bash "$INIT" "$BRK" >/dev/null 2>"$WORK/err"; then
  no "failed rebuild -> init fails" "init succeeded"
else
  ok "failed rebuild -> init fails"
fi
[ "$(q "$BRK" "SELECT id,executor FROM tasks ORDER BY id;" | tr '\n' ' ')" = "a|cli b|robot " ] \
  && ok "failed rebuild -> tasks and rows kept" || no "failed rebuild -> tasks and rows kept" "$(q "$BRK" "SELECT id,executor FROM tasks ORDER BY id;")"

# --- 7. a trigger waggle did not create is not dropped silently ---------------------------
TRG="$WORK/trigger.db"
sqlite3 "$TRG" "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT NOT NULL, status TEXT, priority TEXT, executor TEXT CHECK(executor IN ('claude-desktop','cli','cowork','human')), sprint_id TEXT); CREATE TABLE audit (id TEXT); CREATE TRIGGER tasks_audit AFTER UPDATE ON tasks BEGIN INSERT INTO audit VALUES (new.id); END; INSERT INTO tasks(id,title,executor) VALUES ('a','A','cli');"
if bash "$INIT" "$TRG" >/dev/null 2>"$WORK/err"; then
  no "custom trigger -> init fails" "init succeeded"
else
  grep -q "triggers or indexes waggle did not create" "$WORK/err" && ok "custom trigger -> init fails with a message" || no "custom trigger -> init fails with a message" "$(cat "$WORK/err")"
fi
[ "$(q "$TRG" "SELECT COUNT(*) FROM sqlite_master WHERE type='trigger' AND name='tasks_audit';")" = 1 ] \
  && [ "$(q "$TRG" "SELECT id,executor FROM tasks;")" = "a|cli" ] \
  && ok "custom trigger -> trigger and rows kept" || no "custom trigger -> trigger and rows kept" "changed"

# --- 8. a view that reads tasks stops the rebuild with a message ------------------------
VW="$WORK/view.db"
sqlite3 "$VW" "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT NOT NULL, status TEXT, priority TEXT, executor TEXT CHECK(executor IN ('claude-desktop','cli','cowork','human')), sprint_id TEXT); CREATE VIEW ready AS SELECT id FROM tasks WHERE status='Ready'; INSERT INTO tasks(id,title,executor) VALUES ('a','A','cli');"
if bash "$INIT" "$VW" >/dev/null 2>"$WORK/err"; then
  no "view on tasks -> init fails" "init succeeded"
else
  grep -q "views or triggers that read it" "$WORK/err" && ok "view on tasks -> init fails with a message" || no "view on tasks -> init fails with a message" "$(cat "$WORK/err")"
fi
[ "$(q "$VW" "SELECT COUNT(*) FROM ready;")" = 0 ] && [ "$(q "$VW" "SELECT id,executor FROM tasks;")" = "a|cli" ] \
  && ok "view on tasks -> view and rows kept" || no "view on tasks -> view and rows kept" "changed"

# --- 9. a tasks table that was once renamed (its stored CREATE quotes the name) ---------
RN="$WORK/renamed.db"
sqlite3 "$RN" "CREATE TABLE t0 (id TEXT PRIMARY KEY, title TEXT NOT NULL, status TEXT, priority TEXT, executor TEXT CHECK(executor IN ('claude-desktop','cli','cowork','human')), sprint_id TEXT); ALTER TABLE t0 RENAME TO tasks; INSERT INTO tasks(id,title,executor) VALUES ('a','A','cli');"
bash "$INIT" "$RN" >/dev/null 2>"$WORK/err" && accepts "$RN" ai && [ "$(q "$RN" "SELECT id,executor FROM tasks WHERE id='a';")" = "a|cli" ] \
  && ok "renamed tasks table -> rebuilt, rows kept" || no "renamed tasks table -> rebuilt, rows kept" "$(cat "$WORK/err")"

# --- 10. Executor checks written another way ----------------------------------------------
SP="$WORK/spaced.db"
sqlite3 "$SP" "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT NOT NULL, status TEXT, priority TEXT, executor TEXT CHECK (\"executor\" IN ('cli','human')), sprint_id TEXT);"
bash "$INIT" "$SP" >/dev/null 2>"$WORK/err" && no "spaced custom check -> init fails" "init succeeded" \
  || { grep -q "not the one waggle created" "$WORK/err" && ok "spaced custom check -> init fails with a message" || no "spaced custom check -> init fails with a message" "$(cat "$WORK/err")"; }
EQ="$WORK/equals.db"
sqlite3 "$EQ" "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT NOT NULL, status TEXT, priority TEXT, executor TEXT CHECK(executor = 'cli' OR executor = 'human'), sprint_id TEXT);"
bash "$INIT" "$EQ" >/dev/null 2>"$WORK/err" && no "check without IN that rejects ai -> init fails" "init succeeded" \
  || { grep -q "still rejects Executor 'ai'" "$WORK/err" && ok "check without IN that rejects ai -> init fails with a message" || no "check without IN that rejects ai -> init fails with a message" "$(cat "$WORK/err")"; }
[ "$(q "$EQ" "SELECT COUNT(*) FROM tasks;")" = 0 ] && ok "probe row rolled back" || no "probe row rolled back" "left a row"

# --- 11. a table already using the staging name is not touched ---------------------------
ST="$WORK/staging.db"
sqlite3 "$ST" "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT NOT NULL, status TEXT, priority TEXT, executor TEXT CHECK(executor IN ('claude-desktop','cli','cowork','human')), sprint_id TEXT); INSERT INTO tasks(id,title,executor) VALUES ('a','A','cli'); CREATE TABLE waggle_tasks_rebuild (x); INSERT INTO waggle_tasks_rebuild VALUES (1);"
bash "$INIT" "$ST" >/dev/null 2>"$WORK/err" && no "staging name taken -> init fails" "init succeeded" \
  || { grep -q "already has a table named" "$WORK/err" && [ "$(q "$ST" "SELECT * FROM waggle_tasks_rebuild;")" = 1 ] && [ "$(q "$ST" "SELECT id,executor FROM tasks;")" = "a|cli" ] \
       && ok "staging name taken -> init fails, both tables untouched" || no "staging name taken -> init fails, both tables untouched" "$(cat "$WORK/err")"; }

echo "---- $PASS passed, $FAIL failed ----"
[ "$FAIL" -eq 0 ]
