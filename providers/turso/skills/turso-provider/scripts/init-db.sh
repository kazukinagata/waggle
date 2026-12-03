#!/usr/bin/env bash
# Initialize waggle tables in a Turso database.
#
# Environment:
#   TURSO_URL        (required)
#   TURSO_AUTH_TOKEN (required)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# value <sql>: the first cell of a one-statement query, or "error" when the statement
# failed (Turso reports statement errors inside an HTTP 200 response).
value() {
  "$SCRIPT_DIR/turso-exec.sh" "$1" \
    | jq -r 'if .results[0].type == "ok" then (.results[0].response.result.rows[0][0].value | tostring) else "error" end'
}
# all_ok: every statement result in the pipeline response on stdin is "ok".
all_ok() {
  jq -e '[.results[] | select(.response.type? != "close")] | all(.type == "ok")' >/dev/null
}

# Serialize runs. Two runs at once could interleave the Executor values rebuild (below) with
# the recovery and CREATE TABLE IF NOT EXISTS steps of the other, and drop or strand the
# table. The lock is a table whose creation fails while another run holds it, held from
# here to the end of the script.
if ! "$SCRIPT_DIR/turso-exec.sh" "CREATE TABLE waggle_migration_lock (id INTEGER)" | all_ok; then
  echo "Error: another init-db.sh is running on this database (table waggle_migration_lock exists). Run this again when it has finished. If no other run is going, an earlier run stopped partway: run DROP TABLE waggle_migration_lock, then run this again." >&2
  exit 1
fi
trap '"$SCRIPT_DIR/turso-exec.sh" "DROP TABLE IF EXISTS waggle_migration_lock" > /dev/null || true' EXIT

# Finish an Executor values rebuild (below) that stopped after dropping the old table
# and before renaming the copy. This must run before CREATE TABLE IF NOT EXISTS tasks,
# which would otherwise create an empty tasks table next to the copy.
# Both probes must answer: on an error, creating tasks below would bury the copy.
has_tasks=$(value "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='tasks'")
has_copy=$(value "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='tasks_v6'")
case "$has_tasks:$has_copy" in
  [01]:[01]) ;;
  *) echo "Error: could not read the database's tables (got: $has_tasks / $has_copy); nothing was changed." >&2; exit 1 ;;
esac
# restore_deps: put back task_dependencies rows saved before the swap (a DROP TABLE tasks
# with foreign keys on would have cascade-deleted them), then drop the backup.
restore_deps() {
  local has
  has=$(value "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='waggle_deps_backup'")
  case "$has" in
    0) return 0 ;;
    1) ;;
    *) echo "Error: could not check for a task_dependencies backup (got: $has)." >&2; return 1 ;;
  esac
  # Drop the backup only after its rows are back: the pipeline would run a DROP even
  # after a failed INSERT in the same request.
  "$SCRIPT_DIR/turso-exec.sh" "INSERT OR IGNORE INTO task_dependencies SELECT * FROM waggle_deps_backup" | all_ok \
    || { echo "Error: could not restore task_dependencies from waggle_deps_backup. The backup is kept; run init-db.sh again, or copy its rows back by hand." >&2; return 1; }
  "$SCRIPT_DIR/turso-exec.sh" "DROP TABLE waggle_deps_backup" | all_ok \
    || echo "Warning: task_dependencies is restored, but the backup table waggle_deps_backup could not be dropped. Drop it by hand." >&2
}
if [ "$has_tasks" = "0" ] && [ "$has_copy" = "1" ]; then
  if ! "$SCRIPT_DIR/turso-exec.sh" "ALTER TABLE tasks_v6 RENAME TO tasks" | all_ok; then
    echo "Error: the tasks table is in tasks_v6 after an interrupted rebuild, and renaming it back failed. Rename tasks_v6 to tasks by hand." >&2
    exit 1
  fi
fi
# A run that stopped after the swap but before putting the dependencies back left them in
# waggle_deps_backup: restore them now, whatever the rest of this run does.
if [ "$has_tasks" = "1" ] || [ "$has_copy" = "1" ]; then
  restore_deps || exit 1
fi

"$SCRIPT_DIR/turso-exec.sh" \
  "CREATE TABLE IF NOT EXISTS tasks (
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

# Executor values (waggle 6.0.0). Executor became ai / human; a tasks table created
# before that has a CHECK that rejects 'ai'. SQLite cannot alter a CHECK in place, so
# the table is rebuilt from its own CREATE statement with only the executor list
# changed — columns, their order, and every row are copied as they are. The old runtime
# values stay allowed, because existing rows keep them until they are rewritten.
#
# The HTTP pipeline gives no transaction that stops at the first error, so the rebuild
# is staged and checked: copy, compare row counts, and only then drop and rename. If it
# stops after the drop, the rows are in tasks_v6 and the next run finishes the rename
# (top of this script). Run it while no agent is writing tasks: a write that lands
# between the copy and the drop is lost.
OLD_CHECK="executor IN ('claude-desktop','cli','cowork','human')"
NEW_CHECK="executor IN ('ai','human','cli','claude-code','claude-desktop','cowork')"
OLD_LIT="'$(printf %s "$OLD_CHECK" | sed "s/'/''/g")'"
NEW_LIT="'$(printf %s "$NEW_CHECK" | sed "s/'/''/g")'"
# The check is found with spaces and case ignored, so CHECK (executor IN (...)) written by
# hand is found too.
NORM_SQL="replace(replace(replace(replace(lower(sql),' ',''),char(9),''),char(10),''),char(13),'')"
NEW_NORM="'$(printf %s "$NEW_CHECK" | tr -d ' ' | tr '[:upper:]' '[:lower:]' | sed "s/'/''/g")'"
need=$(value "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='tasks' AND instr($NORM_SQL, 'executorin(') > 0 AND instr($NORM_SQL, $NEW_NORM) = 0")
case "$need" in
  0) ;;
  1)
    if [ "$(value "SELECT instr(sql, $OLD_LIT) > 0 FROM sqlite_master WHERE type='table' AND name='tasks'")" != "1" ]; then
      echo "Error: the tasks table's Executor check is not the one waggle created, so it was not rebuilt. Allow 'ai' in it by hand: $NEW_CHECK" >&2
      exit 1
    fi
    # The rebuild recreates only waggle's own indexes, so a trigger or another index on
    # tasks would be lost silently, and a view reading tasks makes the rename fail. Stop instead.
    if [ "$(value "SELECT COUNT(*) FROM sqlite_master WHERE (tbl_name='tasks' AND (type='trigger' OR (type='index' AND sql IS NOT NULL AND name NOT IN ('idx_tasks_status','idx_tasks_priority','idx_tasks_executor','idx_tasks_sprint','idx_tasks_group_anchor')))) OR (type IN ('view','trigger') AND tbl_name <> 'tasks' AND instr(lower(sql), 'tasks') > 0)")" != "0" ]; then
      echo "Error: the tasks table has triggers or indexes waggle did not create, or views or triggers that read it, and rebuilding it would drop or break them, so it was not rebuilt. Allow 'ai' in its Executor check by hand: $NEW_CHECK" >&2
      exit 1
    fi
    "$SCRIPT_DIR/turso-exec.sh" "DROP TABLE IF EXISTS tasks_v6" | all_ok \
      || { echo "Error: could not clear a leftover tasks_v6 table; nothing was changed." >&2; exit 1; }
    new_sql=$(value "SELECT replace('CREATE TABLE tasks_v6 ' || substr(sql, instr(sql, '(')), $OLD_LIT, $NEW_LIT) FROM sqlite_master WHERE type='table' AND name='tasks'")
    if [ "$new_sql" = "error" ] || ! "$SCRIPT_DIR/turso-exec.sh" "$new_sql" "INSERT INTO tasks_v6 SELECT * FROM tasks" | all_ok; then
      "$SCRIPT_DIR/turso-exec.sh" "DROP TABLE IF EXISTS tasks_v6" > /dev/null || true
      echo "Error: could not copy the tasks table for the new Executor values; nothing was changed." >&2
      exit 1
    fi
    # Compare whole rows, not only the count: an edit that landed after the copy would
    # otherwise be lost silently. This leaves one round trip between the check and the swap.
    n_old=$(value "SELECT COUNT(*) FROM tasks"); n_new=$(value "SELECT COUNT(*) FROM tasks_v6")
    n_diff=$(value "SELECT (SELECT COUNT(*) FROM (SELECT * FROM tasks EXCEPT SELECT * FROM tasks_v6)) + (SELECT COUNT(*) FROM (SELECT * FROM tasks_v6 EXCEPT SELECT * FROM tasks))")
    if [ "$n_diff" != "0" ]; then
      "$SCRIPT_DIR/turso-exec.sh" "DROP TABLE IF EXISTS tasks_v6" > /dev/null || true
      echo "Error: tasks changed while it was being copied ($n_diff rows differ), so it was not replaced; nothing was changed. Run this again while no agent is writing tasks." >&2
      exit 1
    fi
    if [ "$n_old" = "error" ] || [ "$n_old" != "$n_new" ]; then
      "$SCRIPT_DIR/turso-exec.sh" "DROP TABLE IF EXISTS tasks_v6" > /dev/null || true
      echo "Error: the copy of the tasks table has $n_new rows, the table has $n_old; nothing was changed." >&2
      exit 1
    fi
    # The pipeline runs every statement even after one fails, so the DROP below cannot be
    # made conditional on foreign_keys=OFF taking effect. Save the dependency rows first; a
    # cascade from the DROP is then undone by restore_deps.
    if ! "$SCRIPT_DIR/turso-exec.sh" "DROP TABLE IF EXISTS waggle_deps_backup" "CREATE TABLE waggle_deps_backup AS SELECT * FROM task_dependencies" | all_ok; then
      "$SCRIPT_DIR/turso-exec.sh" "DROP TABLE IF EXISTS tasks_v6" > /dev/null || true
      echo "Error: could not save task_dependencies before the rebuild; nothing was changed." >&2
      exit 1
    fi
    if ! "$SCRIPT_DIR/turso-exec.sh" "PRAGMA foreign_keys=OFF" "DROP TABLE tasks" "ALTER TABLE tasks_v6 RENAME TO tasks" | all_ok; then
      if [ "$(value "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='tasks'")" = "1" ] \
         && [ "$(value "SELECT instr(sql, $OLD_LIT) > 0 FROM sqlite_master WHERE type='table' AND name='tasks'")" = "1" ]; then
        "$SCRIPT_DIR/turso-exec.sh" "DROP TABLE IF EXISTS tasks_v6" > /dev/null || true
        restore_deps || true
        echo "Error: could not replace the tasks table for the new Executor values; nothing was changed." >&2
      else
        # The swap went through although a statement reported an error (for one, a failed
        # foreign_keys=OFF before a DROP that then cascaded): put the dependencies back.
        if [ "$(value "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='tasks'")" = "1" ]; then
          restore_deps || true
        fi
        echo "Error: the tasks table rebuild stopped partway. Its rows are kept; run init-db.sh again to finish." >&2
      fi
      exit 1
    fi
    restore_deps || exit 1
    for idx in "idx_tasks_status ON tasks(status)" "idx_tasks_priority ON tasks(priority)" "idx_tasks_executor ON tasks(executor)" "idx_tasks_sprint ON tasks(sprint_id)" "idx_tasks_group_anchor ON tasks(group_anchor_id)"; do
      "$SCRIPT_DIR/turso-exec.sh" "CREATE INDEX IF NOT EXISTS $idx" | all_ok \
        || { echo "Error: could not recreate index ${idx%% *}." >&2; exit 1; }
    done
    ;;
  *)
    echo "Error: could not read the tasks table definition (got: $need)." >&2
    exit 1
    ;;
esac

# Whatever path the Executor check took, a write of 'ai' must now pass it. The probe row is
# rolled back in the same request.
if [ "$(value "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='tasks' AND (instr($NORM_SQL, 'executorin(') > 0 OR instr($NORM_SQL, 'executor=') > 0 OR instr($NORM_SQL, 'executor<>') > 0)")" = "1" ]; then
  probe=$("$SCRIPT_DIR/turso-exec.sh" "BEGIN" "INSERT INTO tasks(id,title,executor) VALUES('waggle-probe-ai','probe','ai')" "ROLLBACK" | jq -r '.results[1].type')
  if [ "$probe" != "ok" ]; then
    echo "Error: the tasks table still rejects Executor 'ai'. Allow 'ai' in its Executor check by hand: $NEW_CHECK" >&2
    exit 1
  fi
fi

echo "Turso database initialized."
