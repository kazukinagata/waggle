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
    claimed_by TEXT,
    lease_until TEXT,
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

# Later columns. An HTTP 200 does not prove a statement succeeded (Turso reports
# statement errors inside a 200 response), so every step checks the statement
# result, and success requires a confirmed count of 1 after the ALTER.
column_count() {
  "$SCRIPT_DIR/turso-exec.sh" \
    "SELECT COUNT(*) AS c FROM pragma_table_info('tasks') WHERE name='$1'" \
    | jq -r 'if .results[0].type == "ok" then (.results[0].response.result.rows[0][0].value | tostring) else "error" end'
}
statement_ok() {
  jq -e '.results[0].type == "ok"' >/dev/null
}
add_column() { # <name> <type and constraints>
  local count
  count=$(column_count "$1") || count="error"
  case "$count" in
    1) ;;
    0)
      # A concurrent init may add the column first; the re-check decides.
      "$SCRIPT_DIR/turso-exec.sh" "ALTER TABLE tasks ADD COLUMN $1 $2" > /dev/null || true
      count=$(column_count "$1") || count="error"
      if [ "$count" != "1" ]; then
        echo "Error: could not add column $1 to tasks (column count after ALTER: $count)." >&2
        exit 1
      fi
      ;;
    *)
      echo "Error: could not read the tasks column set (got: $count)." >&2
      exit 1
      ;;
  esac
}
add_column group_anchor_id "TEXT REFERENCES tasks(id)"
if ! "$SCRIPT_DIR/turso-exec.sh" "CREATE INDEX IF NOT EXISTS idx_tasks_group_anchor ON tasks(group_anchor_id)" | statement_ok; then
  echo "Error: could not create index idx_tasks_group_anchor." >&2
  exit 1
fi

# Execution claim and lease (waggle-protocol § Execution Claim and Lease).
add_column claimed_by TEXT
add_column lease_until TEXT

# Executor values (waggle 6.0.0). Executor became ai / human; a tasks table created
# before that has a CHECK that rejects 'ai'. SQLite cannot alter a CHECK in place, so
# the table is rebuilt from its own CREATE statement with only the executor list
# changed — columns, their order, and every row are copied as they are. The old runtime
# values stay allowed, because existing rows keep them until they are rewritten.
#
#
# The rebuild runs in one transaction on one stream: the statements are sent with the
# stream kept open, their results are read, and only then is COMMIT (or ROLLBACK) sent on
# the same stream. A stream that is never continued times out and rolls back. Other
# writers wait while the transaction holds the write lock, so no edit lands between the
# copy and the swap.
OLD_CHECK="executor IN ('claude-desktop','cli','cowork','human')"
NEW_CHECK="executor IN ('ai','human','cli','claude-code','claude-desktop','cowork')"
OLD_LIT="'$(printf %s "$OLD_CHECK" | sed "s/'/''/g")'"
NEW_LIT="'$(printf %s "$NEW_CHECK" | sed "s/'/''/g")'"
# The check is found with spaces, case and identifier quotes ignored, so CHECK ("executor"
# IN (...)) written by hand is found too.
NORM_SQL="replace(replace(replace(replace(replace(replace(replace(replace(lower(sql),' ',''),char(9),''),char(10),''),char(13),''),'\"',''),'\`',''),'[',''),']','')"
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
    # Dropping tasks would cascade into any other table that references it, if foreign
    # keys stayed on. Only task_dependencies is copied and put back, so stop on any other.
    refs=$(value "SELECT COUNT(*) FROM sqlite_master m, pragma_foreign_key_list(m.name) f WHERE m.type='table' AND f.\"table\"='tasks' AND m.name NOT IN ('tasks','task_dependencies')")
    if [ "$refs" != "0" ]; then
      echo "Error: other tables reference tasks (got: $refs), and rebuilding it could delete their rows, so it was not rebuilt. Allow 'ai' in its Executor check by hand: $NEW_CHECK" >&2
      exit 1
    fi
    # Staging names are reserved for this rebuild. The transaction never leaves them
    # behind, so an existing one belongs to someone else: stop rather than touch it.
    STAGE=waggle_tasks_rebuild; DEPS=waggle_deps_rebuild
    taken=$(value "SELECT COUNT(*) FROM sqlite_master WHERE name IN ('$STAGE','$DEPS')")
    if [ "$taken" != "0" ]; then
      echo "Error: the database already has a table named $STAGE or $DEPS (got: $taken), which the rebuild needs; nothing was changed. Rename it, then run this again." >&2
      exit 1
    fi
    new_sql=$(value "SELECT replace('CREATE TABLE $STAGE ' || substr(sql, instr(sql, '(')), $OLD_LIT, $NEW_LIT) FROM sqlite_master WHERE type='table' AND name='tasks'")
    if [ "$new_sql" = "error" ] || [ -z "$new_sql" ]; then
      echo "Error: could not read the tasks table definition; nothing was changed." >&2
      exit 1
    fi
    # Three requests on one stream. 1: foreign_keys off (it cannot change inside a
    # transaction) and BEGIN, alone, so that nothing destructive is sent unless the
    # transaction has started. 2: the rebuild, inside it; the dependency rows are copied and
    # put back in case the DROP cascades anyway. 3: COMMIT only if every statement of 2
    # succeeded, else ROLLBACK. A stream that is never continued times out and rolls back.
    # The server may name another URL for the rest of the stream (base_url).
    resp=$(TURSO_KEEP_OPEN=1 "$SCRIPT_DIR/turso-exec.sh" "PRAGMA foreign_keys=OFF" "BEGIN") \
      || { echo "Error: could not start the rebuild; nothing was changed." >&2; exit 1; }
    baton=$(printf %s "$resp" | jq -r '.baton // empty')
    base=$(printf %s "$resp" | jq -r '.base_url // empty'); url="${base:-${TURSO_URL:-}}"
    if [ -z "$baton" ] || ! printf %s "$resp" | jq -e '.results[0:2] | all(.type == "ok")' >/dev/null; then
      [ -n "$baton" ] && TURSO_URL="$url" TURSO_BATON="$baton" "$SCRIPT_DIR/turso-exec.sh" "ROLLBACK" > /dev/null 2>&1 || true
      echo "Error: could not turn foreign keys off and start a transaction for the rebuild; nothing was changed." >&2
      exit 1
    fi
    resp=$(TURSO_URL="$url" TURSO_BATON="$baton" TURSO_KEEP_OPEN=1 "$SCRIPT_DIR/turso-exec.sh" \
      "$new_sql" "INSERT INTO $STAGE SELECT * FROM tasks" \
      "CREATE TABLE $DEPS AS SELECT * FROM task_dependencies" "DROP TABLE tasks" \
      "ALTER TABLE $STAGE RENAME TO tasks" "INSERT OR IGNORE INTO task_dependencies SELECT * FROM $DEPS" \
      "DROP TABLE $DEPS") || resp=""
    baton2=$(printf %s "$resp" | jq -r '.baton // empty' 2>/dev/null)
    base=$(printf %s "$resp" | jq -r '.base_url // empty' 2>/dev/null); url="${base:-$url}"
    if [ -n "$baton2" ] && printf %s "$resp" | jq -e '.results | all(.type == "ok")' >/dev/null 2>&1; then
      end=COMMIT
    else
      end=ROLLBACK
    fi
    endresp=$(TURSO_URL="$url" TURSO_BATON="${baton2:-$baton}" "$SCRIPT_DIR/turso-exec.sh" "$end") || endresp=""
    if [ "$end" = ROLLBACK ]; then
      echo "Error: could not rebuild the tasks table for the new Executor values: $(printf %s "$resp" | jq -r '[.results[]? | select(.type == "error") | .error.message] | first // "no answer"' 2>/dev/null); nothing was changed." >&2
      exit 1
    fi
    if ! printf %s "$endresp" | all_ok; then
      # The COMMIT's answer was lost or an error. Only a table that positively has the
      # new check counts as committed.
      if [ "$(value "SELECT instr($NORM_SQL, $NEW_NORM) > 0 FROM sqlite_master WHERE type='table' AND name='tasks'")" != "1" ]; then
        echo "Error: the rebuild's COMMIT did not answer, and the tasks table does not show the new Executor check; it was most likely not changed. Run this again." >&2
        exit 1
      fi
    fi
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
has_check=$(value "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='tasks' AND (instr($NORM_SQL, 'executorin(') > 0 OR instr($NORM_SQL, 'executor=') > 0 OR instr($NORM_SQL, 'executor<>') > 0)")
case "$has_check" in 0|1) ;; *) echo "Error: could not read the tasks table definition to check Executor 'ai' (got: $has_check)." >&2; exit 1 ;; esac
if [ "$has_check" = "1" ]; then
  # BEGIN alone first, so the probe row is never written outside a transaction.
  presp=$(TURSO_KEEP_OPEN=1 "$SCRIPT_DIR/turso-exec.sh" "BEGIN") || presp=""
  pbaton=$(printf %s "$presp" | jq -r '.baton // empty' 2>/dev/null)
  if [ -z "$pbaton" ] || [ "$(printf %s "$presp" | jq -r '.results[0].type')" != "ok" ]; then
    echo "Error: could not start a transaction to check that Executor 'ai' is accepted." >&2
    exit 1
  fi
  purl=$(printf %s "$presp" | jq -r '.base_url // empty'); purl="${purl:-${TURSO_URL:-}}"
  probe=$(TURSO_URL="$purl" TURSO_BATON="$pbaton" "$SCRIPT_DIR/turso-exec.sh" "INSERT INTO tasks(id,title,executor) VALUES('waggle-probe-ai','probe','ai')" "ROLLBACK" | jq -r '.results[0].type')
  if [ "$probe" != "ok" ]; then
    echo "Error: the tasks table still rejects Executor 'ai'. Allow 'ai' in its Executor check by hand: $NEW_CHECK" >&2
    exit 1
  fi
fi

# Purpose and goal before a task can start. Any agent with SQL access can write a task, so
# the rule sits in the database: a task becomes Ready or In Progress only with a non-blank
# description and acceptance_criteria. A task that was already one of the two (written before
# the triggers existed) stays editable, claimable and finishable; what it already has cannot
# be emptied. Created last, so the rebuild above never meets them.
if [ "$(value "SELECT COUNT(*) FROM pragma_table_info('tasks') WHERE name IN ('description','acceptance_criteria')")" != "2" ]; then
  # A trigger that names a missing column makes every later write to the table fail.
  echo "Error: the tasks table has no description or acceptance_criteria column, so the check before Ready was not added." >&2
  exit 1
fi
blank() { printf "trim(coalesce(%s,''),' '||char(9)||char(10)||char(13)||char(12288))=''" "$1"; }
STARTABLE="NEW.status IN ('Ready','In Progress')"
REFUSE="BEGIN SELECT RAISE(ABORT,'waggle: a task needs a description (why) and acceptance_criteria (when it is done) to be Ready or In Progress'); END"
create_trigger() { # <name> <event and condition>
  "$SCRIPT_DIR/turso-exec.sh" "CREATE TRIGGER IF NOT EXISTS $1 $2 $REFUSE" > /dev/null || true
  if [ "$(value "SELECT COUNT(*) FROM sqlite_master WHERE type='trigger' AND tbl_name='tasks' AND name='$1'")" != "1" ]; then
    echo "Error: could not create trigger $1, so the database does not refuse a Ready task without a purpose or goal." >&2
    exit 1
  fi
}
create_trigger waggle_ready_insert "BEFORE INSERT ON tasks WHEN $STARTABLE AND ($(blank NEW.description) OR $(blank NEW.acceptance_criteria))"
create_trigger waggle_ready_update "BEFORE UPDATE ON tasks WHEN $STARTABLE AND (($(blank NEW.description) AND NOT (coalesce(OLD.status,'') IN ('Ready','In Progress') AND $(blank OLD.description))) OR ($(blank NEW.acceptance_criteria) AND NOT (coalesce(OLD.status,'') IN ('Ready','In Progress') AND $(blank OLD.acceptance_criteria))))"

echo "Turso database initialized."
