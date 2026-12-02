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
  executor TEXT CHECK(executor IN ('claude-desktop','cli','cowork','human')),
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

echo "Database initialized at $DB_PATH"
