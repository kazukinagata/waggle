#!/usr/bin/env bash
# Initialize waggle SQLite database with schema.
#
# Usage: init-db.sh [db_path]
#   db_path defaults to ~/.waggle/tasks.db
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

set -euo pipefail

DB_PATH="${1:-$HOME/.waggle/tasks.db}"
mkdir -p "$(dirname "$DB_PATH")"

sqlite3 "$DB_PATH" <<'SQL'
CREATE TABLE IF NOT EXISTS tasks (
  id TEXT PRIMARY KEY DEFAULT (lower(hex(randomblob(16)))),
  title TEXT NOT NULL,
  description TEXT DEFAULT '',
  acceptance_criteria TEXT DEFAULT '',
  status TEXT DEFAULT 'Backlog' CHECK(status IN ('Backlog','Ready','In Progress','In Review','Done','Blocked','Cancelled')),
  priority TEXT CHECK(priority IN ('Urgent','High','Medium','Low')),
  executor TEXT CHECK(executor IN ('ai','human','cli','claude-code','claude-desktop','cowork')),
  requires_review INTEGER DEFAULT 0,
  execution_plan TEXT DEFAULT '',
  working_directory TEXT DEFAULT '',
  session_reference TEXT DEFAULT '',
  dispatched_at TEXT,
  agent_output TEXT DEFAULT '',
  error_message TEXT DEFAULT '',
  context TEXT DEFAULT '',
  artifacts TEXT DEFAULT '',
  repository TEXT,
  start_date TEXT,
  due_date TEXT,
  tags TEXT DEFAULT '[]',
  parent_task_id TEXT REFERENCES tasks(id),
  group_anchor_id TEXT REFERENCES tasks(id),
  project TEXT,
  team TEXT,
  assignee TEXT DEFAULT '[]',
  attachments TEXT DEFAULT '[]',
  issuer TEXT DEFAULT '',
  complexity_score INTEGER,
  backlog_order INTEGER,
  sprint_id TEXT,
  branch TEXT DEFAULT '',
  source_message_id TEXT,
  created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now')),
  updated_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
);

CREATE TABLE IF NOT EXISTS task_dependencies (
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  blocked_by_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  PRIMARY KEY (task_id, blocked_by_id)
);

CREATE TABLE IF NOT EXISTS teams (
  id TEXT PRIMARY KEY DEFAULT (lower(hex(randomblob(16)))),
  name TEXT NOT NULL,
  members TEXT DEFAULT '[]'
);

CREATE TABLE IF NOT EXISTS sprints (
  id TEXT PRIMARY KEY DEFAULT (lower(hex(randomblob(16)))),
  name TEXT NOT NULL,
  goal TEXT DEFAULT '',
  status TEXT DEFAULT 'Planning' CHECK(status IN ('Planning','Active','Completed','Closed')),
  max_concurrent_agents INTEGER DEFAULT 3,
  velocity INTEGER,
  team_id TEXT REFERENCES teams(id),
  created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
);

CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status);
CREATE INDEX IF NOT EXISTS idx_tasks_priority ON tasks(priority);
CREATE INDEX IF NOT EXISTS idx_tasks_executor ON tasks(executor);
CREATE INDEX IF NOT EXISTS idx_tasks_sprint ON tasks(sprint_id);

CREATE TABLE IF NOT EXISTS intake_log (
  message_id TEXT PRIMARY KEY,
  tool_name TEXT CHECK(tool_name IN ('slack','teams','discord')),
  processed_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
);
SQL

# Column migrations for existing databases. CREATE TABLE IF NOT EXISTS above does
# not add columns to a pre-existing tasks table, so add any newer columns here.
# Idempotent — the pragma_table_info guard makes re-runs a no-op, and the
# DEFAULT '[]' backfills existing rows.
if [ "$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM pragma_table_info('tasks') WHERE name='attachments';")" = "0" ]; then
  sqlite3 "$DB_PATH" "ALTER TABLE tasks ADD COLUMN attachments TEXT DEFAULT '[]';"
fi
if [ "$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM pragma_table_info('tasks') WHERE name='start_date';")" = "0" ]; then
  sqlite3 "$DB_PATH" "ALTER TABLE tasks ADD COLUMN start_date TEXT;"
fi

if [ "$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM pragma_table_info('tasks') WHERE name='group_anchor_id';")" = "0" ]; then
  # A concurrent init may add the column between the check and the ALTER; the
  # re-check below is what decides success, not the ALTER's exit code.
  sqlite3 "$DB_PATH" "ALTER TABLE tasks ADD COLUMN group_anchor_id TEXT REFERENCES tasks(id);" 2>/dev/null || true
  if [ "$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM pragma_table_info('tasks') WHERE name='group_anchor_id';")" = "0" ]; then
    echo "Error: could not add column group_anchor_id to tasks." >&2
    exit 1
  fi
fi
sqlite3 "$DB_PATH" "CREATE INDEX IF NOT EXISTS idx_tasks_group_anchor ON tasks(group_anchor_id);"

# Executor values (waggle 6.0.0). Executor became ai / human; a tasks table created
# before that has a CHECK that rejects 'ai'. SQLite cannot alter a CHECK in place, so
# the table is rebuilt from its own CREATE statement with only the executor list
# changed — columns, their order, and every row are copied as they are. The old runtime
# values stay allowed, because existing rows keep them until they are rewritten.
OLD_CHECK="executor IN ('claude-desktop','cli','cowork','human')"
NEW_CHECK="executor IN ('ai','human','cli','claude-code','claude-desktop','cowork')"
# As SQL string literals (single quotes doubled).
OLD_LIT="'$(printf %s "$OLD_CHECK" | sed "s/'/''/g")'"
NEW_LIT="'$(printf %s "$NEW_CHECK" | sed "s/'/''/g")'"
# A table with no Executor check at all already accepts 'ai' and is left alone.
# The check is found with spaces, case and identifier quotes ignored, so CHECK ("executor"
# IN (...)) written by hand is found too.
NORM_SQL="replace(replace(replace(replace(replace(replace(replace(lower(sql),' ',''),char(9),''),char(10),''),char(13),''),'\"',''),'\`',''),'[','')"
NEW_NORM="'$(printf %s "$NEW_CHECK" | tr -d ' ' | tr '[:upper:]' '[:lower:]' | sed "s/'/''/g")'"
if [ "$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='tasks' AND instr($NORM_SQL, 'executorin(') > 0 AND instr($NORM_SQL, $NEW_NORM) = 0;")" = "1" ]; then
  if [ "$(sqlite3 "$DB_PATH" "SELECT instr(sql, $OLD_LIT) > 0 FROM sqlite_master WHERE type='table' AND name='tasks';")" != "1" ]; then
    echo "Error: the tasks table's Executor check is not the one waggle created, so it was not rebuilt. Allow 'ai' in it by hand: $NEW_CHECK" >&2
    exit 1
  fi
  # The rebuild recreates only waggle's own indexes, so a trigger or another index on
  # tasks would be lost silently, and a view reading tasks makes the rename fail. Stop instead.
  if [ "$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM sqlite_master WHERE (tbl_name='tasks' AND (type='trigger' OR (type='index' AND sql IS NOT NULL AND name NOT IN ('idx_tasks_status','idx_tasks_priority','idx_tasks_executor','idx_tasks_sprint','idx_tasks_group_anchor')))) OR (type IN ('view','trigger') AND tbl_name <> 'tasks' AND instr(lower(sql), 'tasks') > 0);")" != "0" ]; then
    echo "Error: the tasks table has triggers or indexes waggle did not create, or views or triggers that read it, and rebuilding it would drop or break them, so it was not rebuilt. Allow 'ai' in its Executor check by hand: $NEW_CHECK" >&2
    exit 1
  fi
  # The staging name is reserved for this rebuild, and the transaction never leaves it
  # behind, so an existing table of that name belongs to someone else: stop.
  STAGE=waggle_tasks_rebuild
  if [ "$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM sqlite_master WHERE name='$STAGE';")" != "0" ]; then
    echo "Error: the database already has a table named $STAGE, which the rebuild needs; nothing was changed. Rename it, then run this again." >&2
    exit 1
  fi
  NEW_SQL="$(sqlite3 "$DB_PATH" "SELECT replace('CREATE TABLE $STAGE ' || substr(sql, instr(sql, '(')), $OLD_LIT, $NEW_LIT) FROM sqlite_master WHERE type='table' AND name='tasks';")"
  # One transaction; -bail stops at the first error and the open transaction is
  # rolled back when sqlite3 exits, so the old table is never dropped without its copy.
  if ! sqlite3 -bail "$DB_PATH" <<SQL
PRAGMA foreign_keys=OFF;
BEGIN;
$NEW_SQL;
INSERT INTO $STAGE SELECT * FROM tasks;
DROP TABLE tasks;
ALTER TABLE $STAGE RENAME TO tasks;
COMMIT;
SQL
  then
    echo "Error: could not rebuild the tasks table for the new Executor values; nothing was changed." >&2
    exit 1
  fi
  sqlite3 "$DB_PATH" "CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status); CREATE INDEX IF NOT EXISTS idx_tasks_priority ON tasks(priority); CREATE INDEX IF NOT EXISTS idx_tasks_executor ON tasks(executor); CREATE INDEX IF NOT EXISTS idx_tasks_sprint ON tasks(sprint_id); CREATE INDEX IF NOT EXISTS idx_tasks_group_anchor ON tasks(group_anchor_id);"
fi

# Whatever path the Executor check took, a write of 'ai' must now pass it.
if [ "$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='tasks' AND (instr($NORM_SQL, 'executorin(') > 0 OR instr($NORM_SQL, 'executor=') > 0 OR instr($NORM_SQL, 'executor<>') > 0);")" = "1" ] \
   && ! err=$(sqlite3 -bail "$DB_PATH" "BEGIN; INSERT INTO tasks(id,title,executor) VALUES('waggle-probe-ai','probe','ai'); ROLLBACK;" 2>&1); then
  echo "Error: the tasks table still rejects Executor 'ai' ($err). Allow 'ai' in its Executor check by hand: $NEW_CHECK" >&2
  exit 1
fi

echo "Database initialized at $DB_PATH"
