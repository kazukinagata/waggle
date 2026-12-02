#!/usr/bin/env bash
# Initialize waggle tables in a Turso database.
#
# Environment:
#   TURSO_URL        (required)
#   TURSO_AUTH_TOKEN (required)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

"$SCRIPT_DIR/turso-exec.sh" \
  "CREATE TABLE IF NOT EXISTS tasks (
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
  )" \
  "CREATE TABLE IF NOT EXISTS task_dependencies (
    task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    blocked_by_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    PRIMARY KEY (task_id, blocked_by_id)
  )" \
  "CREATE TABLE IF NOT EXISTS teams (
    id TEXT PRIMARY KEY DEFAULT (lower(hex(randomblob(16)))),
    name TEXT NOT NULL,
    members TEXT DEFAULT '[]'
  )" \
  "CREATE TABLE IF NOT EXISTS sprints (
    id TEXT PRIMARY KEY DEFAULT (lower(hex(randomblob(16)))),
    name TEXT NOT NULL,
    goal TEXT DEFAULT '',
    status TEXT DEFAULT 'Planning' CHECK(status IN ('Planning','Active','Completed','Closed')),
    max_concurrent_agents INTEGER DEFAULT 3,
    velocity INTEGER,
    team_id TEXT REFERENCES teams(id),
    created_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
  )" \
  "CREATE TABLE IF NOT EXISTS intake_log (
    message_id TEXT PRIMARY KEY,
    tool_name TEXT CHECK(tool_name IN ('slack','teams','discord')),
    processed_at TEXT DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
  )" \
  "CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status)" \
  "CREATE INDEX IF NOT EXISTS idx_tasks_priority ON tasks(priority)" \
  "CREATE INDEX IF NOT EXISTS idx_tasks_executor ON tasks(executor)" \
  "CREATE INDEX IF NOT EXISTS idx_tasks_sprint ON tasks(sprint_id)" > /dev/null

# Column migrations for existing databases. CREATE TABLE IF NOT EXISTS above does
# not add columns to a pre-existing tasks table, so add any newer columns here.
# Compound guarded statements are awkward over the HTTP API, so query the column
# set first, then conditionally ALTER. Idempotent — a no-op once the column exists;
# DEFAULT '[]' backfills existing rows.
has_attachments=$("$SCRIPT_DIR/turso-exec.sh" \
  "SELECT COUNT(*) AS c FROM pragma_table_info('tasks') WHERE name='attachments'" \
  | jq -r '.results[0].response.result.rows[0][0].value')
if [ "$has_attachments" = "0" ]; then
  "$SCRIPT_DIR/turso-exec.sh" "ALTER TABLE tasks ADD COLUMN attachments TEXT DEFAULT '[]'" > /dev/null
fi

has_start_date=$("$SCRIPT_DIR/turso-exec.sh" \
  "SELECT COUNT(*) AS c FROM pragma_table_info('tasks') WHERE name='start_date'" \
  | jq -r '.results[0].response.result.rows[0][0].value')
if [ "$has_start_date" = "0" ]; then
  "$SCRIPT_DIR/turso-exec.sh" "ALTER TABLE tasks ADD COLUMN start_date TEXT" > /dev/null
fi

# group_anchor_id. An HTTP 200 does not prove a statement succeeded (Turso reports
# statement errors inside a 200 response), so every step checks the statement
# result, and success requires a confirmed count of 1 after the ALTER.
group_anchor_count() {
  "$SCRIPT_DIR/turso-exec.sh" \
    "SELECT COUNT(*) AS c FROM pragma_table_info('tasks') WHERE name='group_anchor_id'" \
    | jq -r 'if .results[0].type == "ok" then (.results[0].response.result.rows[0][0].value | tostring) else "error" end'
}
statement_ok() {
  jq -e '.results[0].type == "ok"' >/dev/null
}
count=$(group_anchor_count) || count="error"
case "$count" in
  1) ;;
  0)
    # A concurrent init may add the column first; the re-check decides.
    "$SCRIPT_DIR/turso-exec.sh" "ALTER TABLE tasks ADD COLUMN group_anchor_id TEXT REFERENCES tasks(id)" > /dev/null || true
    count=$(group_anchor_count) || count="error"
    if [ "$count" != "1" ]; then
      echo "Error: could not add column group_anchor_id to tasks (column count after ALTER: $count)." >&2
      exit 1
    fi
    ;;
  *)
    echo "Error: could not read the tasks column set (got: $count)." >&2
    exit 1
    ;;
esac
if ! "$SCRIPT_DIR/turso-exec.sh" "CREATE INDEX IF NOT EXISTS idx_tasks_group_anchor ON tasks(group_anchor_id)" | statement_ok; then
  echo "Error: could not create index idx_tasks_group_anchor." >&2
  exit 1
fi

echo "Turso database initialized."
