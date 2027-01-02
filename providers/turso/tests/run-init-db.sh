#!/usr/bin/env bash
# run-init-db.sh — tests for the Group Anchor migration in turso-provider init-db.sh.
#
# init-db.sh is copied next to a fake turso-exec.sh that answers like the Turso
# /v2/pipeline API (HTTP 200 with per-statement "ok" or "error" results) from a local
# SQLite file, so the migration runs without a Turso account. FAKE_FAIL (a regex)
# makes matching statements return a statement error inside the 200 response.
# FAKE_FK=1 turns foreign keys on for each connection.
#
# Requires bash, jq, python3. Exit 0 only if every case passes.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/../skills/turso-provider/scripts/init-db.sh"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cp "$SRC" "$WORK/init-db.sh"
cat > "$WORK/turso-exec.sh" <<'PY'
#!/usr/bin/env python3
# A stream kept open (TURSO_KEEP_OPEN=1) is emulated by replay: its statements are saved
# under a baton and run again, on one connection, before the statements of the call that
# continues it (TURSO_BATON). A stream that is never continued leaves nothing behind,
# as a real one that times out rolls back.
import json, os, re, sqlite3, sys, uuid
dbpath = os.environ["FAKE_DB"]
db = sqlite3.connect(dbpath, isolation_level=None)  # autocommit; BEGIN/COMMIT/ROLLBACK as sent
if os.environ.get("FAKE_FK"):
    db.execute("PRAGMA foreign_keys=ON")
fail = os.environ.get("FAKE_FAIL")
def run(sql):
    if fail and re.search(fail, sql):
        return {"type": "error", "error": {"message": "SQLite error: injected"}}
    try:
        cur = db.execute(sql)
        rows = [[{"type": "text", "value": str(v)} for v in r] for r in cur.fetchall()]
        return {"type": "ok", "response": {"type": "execute", "result": {"cols": [{"name": d[0]} for d in cur.description or []], "rows": rows}}}
    except Exception as e:
        return {"type": "error", "error": {"message": str(e)}}
saved = []
baton = os.environ.get("TURSO_BATON")
if baton:
    path = f"{dbpath}.baton-{baton}"
    if not os.path.exists(path):
        print(json.dumps({"results": [{"type": "error", "error": {"message": "stream expired"}} for _ in sys.argv[1:]]})); sys.exit(0)
    saved = json.load(open(path)); os.remove(path)
    for sql in saved:
        run(sql)
results = [run(sql) for sql in sys.argv[1:]]
out = {"results": results}
if os.environ.get("TURSO_KEEP_OPEN") == "1":
    if db.in_transaction:
        db.execute("ROLLBACK")  # the replay redoes it when the stream is continued
    nb = uuid.uuid4().hex
    json.dump(saved + sys.argv[1:], open(f"{dbpath}.baton-{nb}", "w"))
    out["baton"] = nb
else:
    if db.in_transaction:
        db.execute("ROLLBACK")  # a closed stream ends its transaction
    results.append({"type": "ok", "response": {"type": "close"}})
print(json.dumps(out))
PY
chmod +x "$WORK/turso-exec.sh"

PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }
col(){ python3 -c "import sqlite3,sys;print(sqlite3.connect(sys.argv[1]).execute(\"SELECT COUNT(*) FROM pragma_table_info('tasks') WHERE name='group_anchor_id'\").fetchone()[0])" "$1"; }
init(){ FAKE_DB="$1" FAKE_FAIL="${2:-}" bash "$WORK/init-db.sh" >/dev/null 2>&1; }
old_db(){ python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute('CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, description TEXT, acceptance_criteria TEXT, status TEXT, priority TEXT, executor TEXT, sprint_id TEXT, parent_task_id TEXT, attachments TEXT, start_date TEXT)');c.execute(\"INSERT INTO tasks (id,title) VALUES ('a','x')\");c.commit()" "$1"; }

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
# An init that stopped after claimed_by: the column SKILL.md probes is still missing, and init finishes the job.
PROBE="$(sed -n "s/^\`name='\([a-z_]*\)'\` with the block above.*/\1/p" "$HERE/../skills/turso-provider/SKILL.md")"
has(){ python3 -c "import sqlite3,sys;print(sqlite3.connect(sys.argv[1]).execute(\"SELECT COUNT(*) FROM pragma_table_info('tasks') WHERE name=?\",(sys.argv[2],)).fetchone()[0])" "$1" "$2"; }
old_db "$WORK/half.db"
init "$WORK/half.db" "ADD COLUMN lease_until"
[ "$(has "$WORK/half.db" claimed_by)" = 1 ] && [ -n "$PROBE" ] && [ "$(has "$WORK/half.db" "$PROBE")" = 0 ] \
  && ok "init stopped between the claim columns -> the probe sees it" || no "init stopped between the claim columns -> the probe sees it" "probe column: $PROBE"
init "$WORK/half.db"; [ "$(has "$WORK/half.db" lease_until)" = 1 ] \
  && ok "next init completes the claim columns" || no "next init completes the claim columns" "lease_until missing"
expect "column probe returns a statement error -> fails" nonzero "$WORK/probe-fails.db" "name='group_anchor_id'"
expect "index creation returns a statement error -> fails" nonzero "$WORK/fresh.db" "idx_tasks_group_anchor"

# --- Execution claim (claimed_by / lease_until) -----------------------------------------
# The statements are the ones SKILL.md tells an agent to run, taken from its text.
python3 - "$HERE/../skills/turso-provider/SKILL.md" "$WORK" "$HERE/../skills/working-shared-board/SKILL.md" <<'PYC'
import re, sqlite3, sys
from datetime import datetime, timedelta, timezone
doc = open(sys.argv[1]).read()
section = doc.split("### Claiming a Task")[1].split("### Get Task")[0]
claim, renew, finish = re.findall(r"^ *\"?(UPDATE tasks.*?RETURNING id;)", section, re.S | re.M)
passed = failed = 0
def check(name, cond):
    global passed, failed
    print(("PASS: " if cond else "FAIL: ") + name)
    passed, failed = passed + bool(cond), failed + (not cond)
def run(sql, **kw):
    for k, v in kw.items(): sql = sql.replace(f"<{k}>", v)
    return len(c.execute(sql).fetchall())
for name in ("fresh", "old"):
    c = sqlite3.connect(f"{sys.argv[2]}/{name}.db")
    cols = {r[1] for r in c.execute("PRAGMA table_info(tasks)")}
    check(f"{name} database -> claim columns present", {"claimed_by", "lease_until"} <= cols)
c = sqlite3.connect(f"{sys.argv[2]}/fresh.db", isolation_level=None)
row = lambda i: c.execute("SELECT status, claimed_by, lease_until, agent_output FROM tasks WHERE id=?", (i,)).fetchone()
ago = (datetime.now(timezone.utc) - timedelta(minutes=1)).strftime("%Y-%m-%dT%H:%M:%SZ")
c.executemany("INSERT INTO tasks(id,title,status,lease_until,description,acceptance_criteria) VALUES(?,?,?,?,'why','done when')", [
    ("r","r","Ready",None), ("b","b","Ready",None), ("x","x","In Progress",ago), ("n","n","In Progress",None)])
c.execute("INSERT INTO task_dependencies VALUES('b','r')")
check("claim a Ready task", run(claim, task_id="r", claim_id="c1") == 1 and row("r")[:2] == ("In Progress", "c1"))
check("second claim gets nothing", run(claim, task_id="r", claim_id="c2") == 0 and row("r")[1] == "c1")
check("blocked task is not claimable", run(claim, task_id="b", claim_id="c1") == 0)
check("lapsed lease can be taken over", run(claim, task_id="x", claim_id="c3") == 1 and row("x")[1] == "c3")
check("no lease -> never taken over", run(claim, task_id="n", claim_id="c4") == 0)
check("renew needs the claim id", run(renew, task_id="r", claim_id="c2") == 0 and run(renew, task_id="r", claim_id="c1") == 1)
check("result needs the claim id", run(finish, task_id="r", claim_id="c2", result="no", next_status="Done") == 0 and row("r")[0] == "In Progress")
check("result ends the claim", run(finish, task_id="r", claim_id="c1", result="ok", next_status="Done") == 1 and row("r") == ("Done", None, None, "ok"))
check("blocker Done -> claimable", run(claim, task_id="b", claim_id="c5") == 1)
# working-shared-board: the same board, reached by an agent that has only a SQL tool
board = re.findall(r"```sql\n(.*?)```", open(sys.argv[3]).read(), re.S)
(b_list, b_claim, b_read, b_inputs, b_renew, b_held, b_giveback, b_done, b_blocked,
 b_names, b_post, b_wait, b_ready, b_back, b_accept, b_sendback) = board
c.executemany("INSERT INTO tasks(id,title,status,executor,assignee,requires_review,lease_until,description,acceptance_criteria) VALUES(?,?,?,?,?,?,?,'why','done when')", [
    ("s1","s1","Ready","ai",'["codex","claude"]',1,None), ("s2","s2","Ready","ai",'["claude"]',0,None),
    ("s3","s3","Ready","human",'["codex"]',0,None), ("s4","s4","In Progress","ai",'["codex"]',0,ago),
    ("s5","s5","Ready","ai","not json",0,None), ("s6","s6","In Progress","ai",'["codex"]',0,None),
    ("s7","s7","Ready","ai",'["codex-2"]',0,None), ("s8","s8","Ready","ai",None,0,None)])
me = {"your_name": "codex"}
ids = [r[0] for r in c.execute(b_list.replace("<your_name>", "codex"))]
# 20 waiting tasks of a higher priority must not push the one that can start out of the list
q = sqlite3.connect(f"{sys.argv[2]}/fresh.db"); q.execute("DELETE FROM task_dependencies"); q.execute("DELETE FROM tasks")
q.executemany("INSERT INTO tasks(id,title,status,priority,executor,assignee,description,acceptance_criteria) VALUES(?,?,?,?,'ai',?,'why','done when')",
    [("gate","gate","Backlog","High",'["claude"]'), ("go","go","Ready","Medium",'["codex"]')]
    + [(f"w{i}",f"w{i}","Ready","High",'["codex"]') for i in range(20)])
q.executemany("INSERT INTO task_dependencies VALUES(?,'gate')", [(f"w{i}",) for i in range(20)])
check("board: waiting tasks do not hide one that can start",
      [r[0] for r in q.execute(b_list.replace("<your_name>", "codex"))] == ["go"])
q.close()  # not committed: fresh.db is unchanged
check("board: lists only this agent's open AI tasks", sorted(ids) == ["s1", "s4"])
check("board: another agent's task is not claimable", run(b_claim, task_id="s2", claim_id="d1", **me) == 0)
check("board: a longer name is not this agent", run(b_claim, task_id="s7", claim_id="d1", **me) == 0)
# A token limited to these tables is refused any other table, json_each included.
# An agent that fills in placeholders by program must not catch a comparison: the rule in the text tells them apart.
check("board: every < or > in a statement is a named placeholder or has a space beside it",
      not re.search(r"[<>]", re.sub(r"<[a-z][^<>\n]*[a-z]>| [<>]=? ", "", "".join(board))))
check("board: no json_each", "json_each" not in "".join(board))
check("board: a human task is not claimable", run(b_claim, task_id="s3", claim_id="d1", **me) == 0)
check("board: claim, then the plugin's own claim gets nothing",
      run(b_claim, task_id="s1", claim_id="d1", **me) == 1 and run(claim, task_id="s1", claim_id="c9") == 0)
check("board: read works", run(b_read, task_id="s1") == 1)
check("board: reads the result of the task it waited for",
      c.execute(b_inputs.replace("<task_id>", "b")).fetchall() == [("r", "ok", c.execute("SELECT artifacts FROM tasks WHERE id='r'").fetchone()[0])])
check("board: renew needs the claim id", run(b_renew, task_id="s1", claim_id="zz") == 0 and run(b_renew, task_id="s1", claim_id="d1") == 1)
check("board: result needs the claim id", run(b_done, task_id="s1", claim_id="zz", result="no") == 0)
check("board: a garbled result is refused and the task stays held",
      run(b_done, task_id="s1", claim_id="d1", result="??: PR #113 ?????") == 0 and row("s1")[:2] == ("In Progress", "d1"))
check("board: Requires Review -> In Review", run(b_done, task_id="s1", claim_id="d1", result="直った。本当に?") == 1 and row("s1") == ("In Review", None, None, "直った。本当に?"))
check("board: lapsed lease taken over, then Blocked",
      run(b_claim, task_id="s4", claim_id="d2", **me) == 1
      and run(b_blocked.replace("<what is missing, and who can supply it>", "no access"), task_id="s4", claim_id="d2") == 1
      and row("s4")[0] == "Blocked")
# posting: a complete task is claimable, an empty one is refused, a waiting one is made Ready last
def post(**kw):
    sql = b_post
    for k, v in {"title": "t", "description": "why", "criteria": "done when", "context": "", "status": "Ready",
                 "priority": "Medium", "review": "0", "receiver": "codex", "your_name": "claude", **kw}.items(): sql = sql.replace(f"<{k}>", v)
    r = c.execute(sql).fetchone()
    return r and r[0]
p1 = post()
check("board: a posted task is listed for its receiver", p1 in [r[0] for r in c.execute(b_list.replace("<your_name>", "codex"))])
for miss in ("description", "criteria"):
    try: post(**{miss: " "}); refused = ""
    except sqlite3.Error as e: refused = str(e)
    check(f"board: posting Ready with an empty {miss} is refused, and says why", "waggle:" in refused)
check("board: a garbled task is not posted", post(description="?????") is None)
p2 = post(status="Backlog")
check("board: only the poster links it, and only to a task that exists",
      run(b_wait, task_id=p2, blocker_id=p1, your_name="muse") == 0
      and run(b_wait, task_id=p2, blocker_id="gone", your_name="claude") == 0
      and run(b_wait, task_id=p1, blocker_id=p2, your_name="claude") == 0
      and run(b_wait, task_id=p2, blocker_id=p1, your_name="claude") == 1)
check("board: a waiting task is made Ready, and not claimable yet",
      run(b_ready, task_id=p2, your_name="claude") == 1 and run(b_claim, task_id=p2, claim_id="d1", **me) == 0)
check("board: only the poster makes it Ready", run(b_ready, task_id=post(status="Backlog"), your_name="muse") == 0)
# what came back to the poster: only the poster accepts it or sends it back
p3 = post(review="1"); run(b_claim, task_id=p3, claim_id="d3", **me); run(b_done, task_id=p3, claim_id="d3", result="done")
back = lambda who: [r[0] for r in c.execute(b_back.replace("<your_name>", who))]
check("board: a posted task that asks for a review comes back to its poster only", p3 in back("claude") and p3 not in back("muse"))
seen = lambda i, sql: run(sql, task_id=i, your_name="claude", **{"updated_at you read": c.execute("SELECT updated_at FROM tasks WHERE id=?", (i,)).fetchone()[0]})
c.execute("UPDATE tasks SET updated_at = '2026-01-01T00:00:00Z' WHERE id=?", (p3,))
old = {"updated_at you read": "2026-01-01T00:00:00Z"}
send = b_sendback.replace("<what to change, or the answer>", "add a test")
check("board: only the poster sends it back, and the reason reaches the receiver",
      run(send, task_id=p3, your_name="muse", **old) == 0 and run(send, task_id=p3, your_name="claude", **old) == 1
      and c.execute("SELECT status, context FROM tasks WHERE id=?", (p3,)).fetchone() == ("Ready", "\nadd a test"))
run(b_claim, task_id=p3, claim_id="d4", **me); run(b_done, task_id=p3, claim_id="d4", result="done")
check("board: what was read before the send-back can neither accept nor send back the new result",
      run(b_accept, task_id=p3, your_name="claude", **old) == 0 and run(send, task_id=p3, your_name="claude", **old) == 0 and row(p3)[0] == "In Review")
check("board: only the poster accepts it, and only once",
      seen(p3, b_accept.replace("<your_name>", "muse")) == 0 and seen(p3, b_accept) == 1 and seen(p3, b_accept) == 0 and row(p3)[0] == "Done")
for name, sql, end in (("accepted", b_accept, "Done"), ("sent back", send, "Ready")):
    i = post(review="1"); c.execute("UPDATE tasks SET status = 'In Review', updated_at = NULL WHERE id=?", (i,))
    check(f"board: a result without an updated_at can be {name}",
          run(sql.replace("'<updated_at you read>'", "NULL"), task_id=i, your_name="claude") == 1 and row(i)[0] == end)
q = sqlite3.connect(":memory:"); q.execute("CREATE TABLE tasks (assignee TEXT, issuer TEXT)")
q.executemany("INSERT INTO tasks VALUES (?,?)", [(f'["a{i}"]', f"p{j}") for i in range(9) for j in range(9)] + [('["zed"]', "p1"), (None, None)])
check("board: the name check finds a receiver on a board with many pairs of names",
      {'["zed"]', "p1", '["a8"]'} <= {r[0] for r in q.execute(b_names)})
q.close()
# giving back a task whose agent stopped: what was seen must still hold
p4 = post(); run(b_claim, task_id=p4, claim_id="d5", **me)
seen = {r[0]: r for r in c.execute(b_held)}.get(p4)
give = lambda claim_id, lease: run(b_giveback.replace("<claimed_by you read>", claim_id).replace("<lease_until you read>", lease), task_id=p4)
check("board: a held task is listed with its claim and lease", seen is not None and (seen[3], seen[5]) == row(p4)[1:3])
check("board: another claim or another lease gives nothing back", give("zz", seen[5]) == 0 and give("d5", ago) == 0)
c.execute("INSERT INTO tasks(id,title,status,executor,assignee,claimed_by,description,acceptance_criteria) VALUES('nl','nl','In Progress','ai','[\"codex\"]','d7','why','done when')")
check("board: a held task without a lease can be given back",
      run(b_giveback.replace("<claimed_by you read>", "d7").replace("'<lease_until you read>'", "NULL"), task_id="nl") == 1 and row("nl")[0] == "Ready")
check("board: given back, it can be taken, and the old holder's result is refused",
      give("d5", seen[5]) == 1 and run(b_claim, task_id=p4, claim_id="d6", **me) == 1
      and run(b_done, task_id=p4, claim_id="d5", result="late") == 0 and row(p4)[1] == "d6")
norm = lambda s: " ".join(s.split())
where = lambda s: norm(s).split("WHERE ", 1)[1].rstrip(";")
own = " AND executor IN ('ai','cli','claude-code','claude-desktop','cowork') AND instr(assignee, '\"<your_name>\"') > 0"
check("board: claims under the provider's own condition", norm(where(b_claim)).replace(own, "") == norm(where(claim)))
sys.exit(1 if failed else 0)
PYC
[ $? -eq 0 ] && ok "execution claim statements" || no "execution claim statements" "see above"

# turso-exec.sh accepts the libsql:// form that Turso shows
mkdir -p "$WORK/bin"
printf '#!/bin/sh\nfor a; do case "$a" in http*|libsql*) echo "$a" > "$URL_LOG";; esac; done\nprintf "{}\\n200"\n' > "$WORK/bin/curl"
chmod +x "$WORK/bin/curl"
URL_LOG="$WORK/url" PATH="$WORK/bin:$PATH" TURSO_URL="libsql://db-org.turso.io" TURSO_AUTH_TOKEN=t \
  bash "$HERE/../skills/turso-provider/scripts/turso-exec.sh" "SELECT 1" >/dev/null
[ "$(cat "$WORK/url")" = "https://db-org.turso.io/v2/pipeline" ] && ok "libsql:// URL -> https" || no "libsql:// URL -> https" "$(cat "$WORK/url")"

# --- Executor values (waggle 6.0.0) ---------------------------------------------------
# A database created by the pre-6.0.0 init-db.sh has a CHECK that rejects 'ai'.
sq(){ python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);r=c.execute(sys.argv[2]).fetchall();c.commit();print('\n'.join('|'.join('' if v is None else str(v) for v in row) for row in r))" "$1" "$2" 2>&1; }
accepts(){ python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(\"INSERT INTO tasks(id,title,executor) VALUES(?,?,?)\",(sys.argv[2],'t',sys.argv[2]));c.commit()" "$1" "$2" 2>/dev/null; }
pre6_db(){ python3 - "$1" <<'PYX'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.executescript("""
CREATE TABLE tasks (
  id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT, acceptance_criteria TEXT, status TEXT, priority TEXT,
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
# migrated <name> <db> <rows-before>: rows kept, ai accepted, no staging table left.
migrated(){
  if [ "$(sq "$2" "$ROWS")" != "$3" ]; then no "$1" "rows changed: $(sq "$2" "$ROWS")"; return; fi
  if ! accepts "$2" ai; then no "$1" "ai rejected"; return; fi
  if [ "$(sq "$2" "SELECT COUNT(*) FROM sqlite_master WHERE name LIKE 'waggle_%_rebuild'")" != 0 ]; then no "$1" "staging table left"; return; fi
  ok "$1"
}
# unchanged <name> <db> <rows-before>: old table and rows as they were, no staging table left.
unchanged(){
  if [ "$(sq "$2" "$ROWS")" != "$3" ]; then no "$1" "rows changed: $(sq "$2" "$ROWS")"; return; fi
  if accepts "$2" ai; then no "$1" "ai accepted, so the table was replaced"; return; fi
  if [ "$(sq "$2" "SELECT COUNT(*) FROM sqlite_master WHERE name LIKE 'waggle_%_rebuild'")" != 0 ]; then no "$1" "staging table left"; return; fi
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
[ "$(ls "$WORK" | grep -c baton)" = 0 ] && ok "no stream left open" || no "no stream left open" "$(ls "$WORK" | grep baton)"

# An old check on [executor] in square brackets is found too: init must not report success while ai is refused.
python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(\"CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, description TEXT, acceptance_criteria TEXT, status TEXT, priority TEXT, sprint_id TEXT, parent_task_id TEXT, [executor] TEXT CHECK ([executor] IN ('claude-desktop','cli','cowork','human')))\");c.commit()" "$WORK/brk.db"
if init "$WORK/brk.db" && ! accepts "$WORK/brk.db" ai; then no "old check in square brackets -> no false success" "exit 0, ai refused"; else ok "old check in square brackets -> no false success"; fi

# A failure at any step of the rebuild rolls the whole transaction back.
n=0
for step in "^BEGIN$" "^CREATE TABLE waggle_tasks_rebuild" "^INSERT INTO waggle_tasks_rebuild" "^CREATE TABLE waggle_deps_rebuild" "^DROP TABLE tasks$" "RENAME TO tasks$" "^INSERT OR IGNORE INTO task_dependencies" "^DROP TABLE waggle_deps_rebuild" "^COMMIT$"; do
  n=$((n+1)); db="$WORK/f$n.db"; pre6_db "$db"; before="$(sq "$db" "$ROWS")"
  init "$db" "$step" && no "fails at $step -> init fails" "exit 0" || unchanged "fails at $step -> init fails, nothing changed" "$db" "$before"
  [ "$(sq "$db" "SELECT * FROM task_dependencies")" = "b|a" ] || no "fails at $step -> dependencies kept" "$(sq "$db" "SELECT * FROM task_dependencies")"
done

# Foreign keys on: the rebuild turns them off first and keeps the dependencies. If turning
# them off fails, nothing destructive is sent.
pre6_db "$WORK/e12.db"; before="$(sq "$WORK/e12.db" "$ROWS")"
FAKE_DB="$WORK/e12.db" FAKE_FK=1 bash "$WORK/init-db.sh" >/dev/null 2>&1 \
  && migrated "foreign keys on -> rebuilt" "$WORK/e12.db" "$before" || no "foreign keys on -> rebuilt" "failed"
[ "$(sq "$WORK/e12.db" "SELECT * FROM task_dependencies")" = "b|a" ] && ok "foreign keys on -> dependencies kept" || no "foreign keys on -> dependencies kept" "$(sq "$WORK/e12.db" "SELECT * FROM task_dependencies")"
pre6_db "$WORK/e17.db"; sq "$WORK/e17.db" "DELETE FROM tasks WHERE id='d'" >/dev/null; before="$(sq "$WORK/e17.db" "$ROWS")"
FAKE_DB="$WORK/e17.db" FAKE_FK=1 FAKE_FAIL="^PRAGMA foreign_keys=OFF" bash "$WORK/init-db.sh" >/dev/null 2>&1 \
  && no "foreign_keys=OFF fails -> init fails" "exit 0" || unchanged "foreign_keys=OFF fails -> init fails, nothing changed" "$WORK/e17.db" "$before"
[ "$(sq "$WORK/e17.db" "SELECT * FROM task_dependencies")" = "b|a" ] && ok "foreign_keys=OFF fails -> dependencies kept" || no "foreign_keys=OFF fails -> dependencies kept" "$(sq "$WORK/e17.db" "SELECT * FROM task_dependencies")"

# Another table that references tasks could lose rows to a cascade: stop instead.
pre6_db "$WORK/e18.db"; sq "$WORK/e18.db" "CREATE TABLE notes (task_id TEXT REFERENCES tasks(id) ON DELETE CASCADE)" >/dev/null; sq "$WORK/e18.db" "INSERT INTO notes VALUES ('a')" >/dev/null
before="$(sq "$WORK/e18.db" "$ROWS")"
FAKE_DB="$WORK/e18.db" bash "$WORK/init-db.sh" >/dev/null 2>"$WORK/err18" && no "other table references tasks -> init fails" "exit 0" \
  || { grep -q "other tables reference tasks" "$WORK/err18" && [ "$(sq "$WORK/e18.db" "SELECT * FROM notes")" = a ] && ok "other table references tasks -> init fails, its rows kept" || no "other table references tasks -> init fails, its rows kept" "$(cat "$WORK/err18")"; }

# The final ai probe starts its transaction alone: if BEGIN fails, no probe row is written.
FAKE_DB="$WORK/e1.db" FAKE_FAIL="^BEGIN$" bash "$WORK/init-db.sh" >/dev/null 2>&1 && no "probe BEGIN fails -> init fails" "exit 0" \
  || { [ "$(sq "$WORK/e1.db" "SELECT COUNT(*) FROM tasks WHERE id='waggle-probe-ai'")" = 0 ] && ok "probe BEGIN fails -> init fails, no probe row" || no "probe BEGIN fails -> init fails, no probe row" "row left"; }

# A table already using a staging name is not touched.
pre6_db "$WORK/e2.db"; sq "$WORK/e2.db" "CREATE TABLE waggle_tasks_rebuild (x)" >/dev/null; sq "$WORK/e2.db" "INSERT INTO waggle_tasks_rebuild VALUES (1)" >/dev/null; before="$(sq "$WORK/e2.db" "$ROWS")"
FAKE_DB="$WORK/e2.db" bash "$WORK/init-db.sh" >/dev/null 2>"$WORK/err2" && no "staging name taken -> init fails" "exit 0" \
  || { [ "$(sq "$WORK/e2.db" "SELECT * FROM waggle_tasks_rebuild")" = 1 ] && [ "$(sq "$WORK/e2.db" "$ROWS")" = "$before" ] && grep -q "already has a table named" "$WORK/err2" && ok "staging name taken -> init fails, both tables untouched" || no "staging name taken -> init fails, both tables untouched" "$(cat "$WORK/err2")"; }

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
FAKE_DB="$WORK/e9.db" bash "$WORK/init-db.sh" >/dev/null 2>"$WORK/err9" && no "view on tasks -> init fails" "exit 0" || unchanged "view on tasks -> init fails, nothing changed" "$WORK/e9.db" "$before"
grep -q "views or triggers that read it" "$WORK/err9" && ok "view on tasks -> says why" || no "view on tasks -> says why" "$(cat "$WORK/err9")"

# Executor checks written another way: found despite spacing, and never a success while 'ai' is rejected.
python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(\"CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, sprint_id TEXT, parent_task_id TEXT, attachments TEXT, start_date TEXT, group_anchor_id TEXT, executor TEXT CHECK (\\\"executor\\\" IN ('cli','human')))\");c.commit()" "$WORK/e15.db"
FAKE_DB="$WORK/e15.db" bash "$WORK/init-db.sh" >/dev/null 2>"$WORK/err15" && no "spaced custom check -> init fails" "exit 0" \
  || { grep -q "not the one waggle created" "$WORK/err15" && ok "spaced custom check -> init fails, found as a custom check" || no "spaced custom check -> init fails, found as a custom check" "$(cat "$WORK/err15")"; }
python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(\"CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, sprint_id TEXT, parent_task_id TEXT, attachments TEXT, start_date TEXT, group_anchor_id TEXT, executor TEXT CHECK(executor = 'cli' OR executor = 'human'))\");c.commit()" "$WORK/e16.db"
init "$WORK/e16.db" && no "check without IN that rejects ai -> init fails" "exit 0" \
  || { [ "$(sq "$WORK/e16.db" "SELECT COUNT(*) FROM tasks")" = 0 ] && ok "check without IN that rejects ai -> init fails, probe rolled back" || no "check without IN that rejects ai -> init fails, probe rolled back" "row left"; }

# A tasks table that was once renamed (its stored CREATE quotes the name) is rebuilt.
pre6_db "$WORK/e11.db"; 
sq "$WORK/e11.db" "ALTER TABLE tasks RENAME TO t0" >/dev/null; sq "$WORK/e11.db" "ALTER TABLE t0 RENAME TO tasks" >/dev/null
before="$(sq "$WORK/e11.db" "$ROWS")"
init "$WORK/e11.db" && migrated "renamed tasks table -> rebuilt" "$WORK/e11.db" "$before" || no "renamed tasks table -> rebuilt" "init failed"

# --- Purpose and goal (description, acceptance_criteria) before Ready ---------------------
# The database refuses to let a task become startable while one of the two is empty.
FULL="'why','done when'"
refuses(){ sq "$1" "$2" | grep -q "waggle: a task needs" && ok "$3" || no "$3" "$(sq "$1" "$2")"; }
takes(){ local out; out="$(sq "$1" "$2")"; [ -z "$out" ] && ok "$3" || no "$3" "$out"; }
g="$WORK/gate.db"; init "$g"
refuses "$g" "INSERT INTO tasks(title,status) VALUES('x','Ready')" "empty task -> INSERT as Ready refused"
refuses "$g" "INSERT INTO tasks(title,status) VALUES('x','In Progress')" "empty task -> INSERT as In Progress refused"
refuses "$g" "INSERT INTO tasks(title,status,description) VALUES('x','Ready','why')" "no goal -> refused"
refuses "$g" "INSERT INTO tasks(title,status,acceptance_criteria) VALUES('x','Ready','done when')" "no purpose -> refused"
refuses "$g" "INSERT INTO tasks(title,status,description,acceptance_criteria) VALUES('x','Ready',NULL,NULL)" "NULL -> refused"
refuses "$g" "INSERT INTO tasks(title,status,description,acceptance_criteria) VALUES('x','Ready',char(12288,10,13,9,32),'done when')" "only blanks (full-width too) -> refused"
refuses "$g" "INSERT INTO tasks(title,status,executor) VALUES('x','Ready','human')" "a person's task -> refused too"
[ "$(sq "$g" "SELECT COUNT(*) FROM tasks")" = 0 ] && ok "refused -> nothing written" || no "refused -> nothing written" "rows left"
takes "$g" "INSERT INTO tasks(id,title,status,description,acceptance_criteria) VALUES('ok','x','Ready',$FULL)" "complete task, no context, no plan -> Ready"
takes "$g" "INSERT INTO tasks(id,title) VALUES('b','x')" "empty task -> Backlog"
for st in "Ready" "In Progress"; do refuses "$g" "UPDATE tasks SET status='$st' WHERE id='b'" "empty Backlog task -> $st refused"; done
for st in "Blocked" "Done" "Cancelled"; do takes "$g" "UPDATE tasks SET status='$st' WHERE id='b'" "empty task -> $st"; done
takes "$g" "UPDATE tasks SET status='Ready', description='why', acceptance_criteria='done when' WHERE id='b'" "filled in the same UPDATE -> Ready"
refuses "$g" "UPDATE tasks SET description='' WHERE id='ok'" "emptying a Ready task -> refused"
takes "$g" "UPDATE tasks SET status='Backlog', description='' WHERE id='ok'" "back to Backlog and emptied -> allowed"
sqltrg="$(sq "$g" "SELECT name,sql FROM sqlite_master WHERE type='trigger' ORDER BY name")"
init "$g" && [ "$(sq "$g" "SELECT name,sql FROM sqlite_master WHERE type='trigger' ORDER BY name")" = "$sqltrg" ] && ok "re-run -> triggers unchanged" || no "re-run -> triggers unchanged" "changed or failed"

# A board in use: an empty Ready task from before stays, can be edited, claimed and finished.
g="$WORK/gate-old.db"; init "$g"; for t in insert update; do sq "$g" "DROP TRIGGER IF EXISTS waggle_ready_$t" >/dev/null; done
sq "$g" "INSERT INTO tasks(id,title,status) VALUES('old','x','Ready'),('run','y','In Progress')" >/dev/null
init "$g" || no "board in use -> init" "failed"
[ "$(sq "$g" "SELECT COUNT(*) FROM tasks")" = 2 ] && ok "empty Ready task from before -> kept" || no "empty Ready task from before -> kept" "lost"
takes "$g" "UPDATE tasks SET priority='High' WHERE id='old'" "empty Ready task from before -> editable"
takes "$g" "UPDATE tasks SET status='In Progress' WHERE id='old'" "empty Ready task from before -> claimable"
takes "$g" "UPDATE tasks SET status='Ready' WHERE id='run'" "empty running task from before -> can be given back"
takes "$g" "UPDATE tasks SET status='Done', agent_output='r' WHERE id='old'" "empty task from before -> can be finished"

pre6_db "$WORK/gate6.db"; init "$WORK/gate6.db"
refuses "$WORK/gate6.db" "UPDATE tasks SET status='Ready' WHERE id='a'" "rebuilt pre-6.0.0 database -> refuses too"
for t in insert update; do
  db="$WORK/gatefail-$t.db"
  FAKE_DB="$db" FAKE_FAIL="CREATE TRIGGER.*waggle_ready_$t" bash "$WORK/init-db.sh" >/dev/null 2>"$WORK/errg" && no "trigger $t fails -> init fails" "exit 0" \
    || { grep -q "waggle_ready_$t" "$WORK/errg" && ok "trigger $t fails -> init fails and says so" || no "trigger $t fails -> init fails and says so" "$(cat "$WORK/errg")"; }
done
# A trigger that names a missing column would make every later write fail, so none is created.
python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute('CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, priority TEXT, executor TEXT, sprint_id TEXT)');c.commit()" "$WORK/gatecol.db"
init "$WORK/gatecol.db" && no "no description column -> init fails" "exit 0" \
  || takes "$WORK/gatecol.db" "INSERT INTO tasks(id,title,status) VALUES('x','x','Backlog')" "no description column -> init fails, table still writable"

# --- query-tasks.sh with the filters of SKILL.md -----------------------------------------
# A name that is part of another name is somebody else, and "_" in a name stands for itself only.
cp "$HERE/../skills/turso-provider/scripts/query-tasks.sh" "$WORK/query-tasks.sh"
q="$WORK/query.db"; init "$q"
sq "$q" "INSERT INTO tasks(id,title,description,acceptance_criteria,status,executor,assignee,issuer) VALUES
 ('mine','t','why','done when','Ready','ai','[\"a_b\"]','x'), ('both','t','why','done when','In Progress','ai','[\"z\",\"a_b\"]','x'),
 ('longer','t','why','done when','Ready','ai','[\"a_b-cloud\"]','x'), ('wild','t','why','done when','In Progress','ai','[\"a-b\"]','x'),
 ('posted','t','why','done when','Ready','ai','[]','a_b'), ('theirs','t','why','done when','Ready','ai','[]','a_b-cloud')" >/dev/null
filter(){ python3 - "$HERE/../skills/turso-provider/SKILL.md" "$1" <<'PYF'
import sys
row = [l for l in open(sys.argv[1], encoding="utf-8") if l.startswith(f"| {sys.argv[2]}")]
print(row[0].split("|", 2)[2].strip(" |\n").strip("`").replace("<user_id>", "a_b"))
PYF
}
finds(){ local got; got=$(FAKE_DB="$q" bash "$WORK/query-tasks.sh" "$(filter "$1")" 2>&1 | jq -r '[.results[].id]|sort|join(" ")' 2>&1)
  [ "$got" = "$2" ] && ok "filter: $1" || no "filter: $1" "got: $got, expected: $2"; }
finds "Assigned to current user" "both mine"
finds "Owned by user" "both mine posted"
finds "In Progress tasks" "both"
FAKE_DB="$q" bash "$WORK/query-tasks.sh" "t.status = Ready" >/dev/null 2>"$WORK/errq" && no "a refused query -> fails and says why" "exit 0" \
  || { grep -q "no such column: Ready" "$WORK/errq" && ok "a refused query -> fails and says why" || no "a refused query -> fails and says why" "$(cat "$WORK/errq")"; }

# --- The shell commands of SKILL.md, run as they are written, with text that a shell likes to change ---
cat > "$WORK/bin/curl" <<'PYQ'
#!/usr/bin/env python3
import json, os, sqlite3, sys
db = sqlite3.connect(os.environ["FAKE_DB"], isolation_level=None)
for r in json.load(sys.stdin)["requests"][:1]:
    try: res = {"type": "ok", "response": {"result": {"cols": [], "rows": [[{"type": "text", "value": v} for v in x] for x in db.execute(r["stmt"]["sql"])]}}}
    except sqlite3.Error as e: res = {"type": "error", "error": {"message": str(e)}}
print(json.dumps({"results": [res]})); print(200)
PYQ
python3 - "$HERE/../skills/turso-provider" "$WORK" <<'PYS'
import json, os, re, sqlite3, subprocess, sys
skill, work = sys.argv[1:]; doc = open(f"{skill}/SKILL.md", encoding="utf-8").read(); db = f"{work}/fresh.db"
text = "it's `echo ran` $(echo ran) \"quoted\" $HOME \\n 日本語\nsecond line"
esc = lambda v: v.replace("'", "''")
env = {**os.environ, "PATH": f"{work}/bin:{os.environ['PATH']}", "FAKE_DB": db, "TURSO_URL": "https://x", "TURSO_AUTH_TOKEN": "t"}
failed = 0
def check(name, cond, why=""):
    global failed
    print(("PASS: " if cond else f"FAIL: ({why}) ") + name); failed += not cond
def sh(code, **kw):
    for k, v in {"title": "t", "status": "In Progress", "priority": "Low", "executor": "ai", "0|1": "0", "plan": "", "dir": "", **kw}.items(): code = code.replace(f"<{k}>", v)
    code = code.replace("${CLAUDE_SKILL_DIR}", skill).replace("<absolute_path_to_turso_exec_sh>", f"{skill}/scripts/turso-exec.sh")
    return subprocess.run(["bash", "-c", code], env=env, capture_output=True, text=True)
def block(head): return re.search(r"```bash\n(.*?)```", doc.split(head)[1], re.S).group(1)
def one(sql, *a): return (sqlite3.connect(db).execute(sql, a).fetchone() or [None])[0]
r = sh(block("### Create Task"), description=esc(text), criteria=esc(text), assignee_json='["anna"]').stdout
tid = json.loads(r)["results"][0]["response"]["result"]["rows"][0][0]["value"] if '"value"' in r else ""
check("create: the text and the names arrive as they were given",
      (one("SELECT description FROM tasks WHERE id=?", tid), one("SELECT assignee FROM tasks WHERE id=?", tid)) == (text, '["anna"]'), r)
hold = lambda: sqlite3.connect(db, isolation_level=None).execute("UPDATE tasks SET status='In Progress', claimed_by='c', agent_output='', error_message='' WHERE id=?", (tid,))
hold(); r = sh(block("### Update Task"), field="context", value=esc(text), task_id=tid)
check("update: the text arrives as it was given", one("SELECT context FROM tasks WHERE id=?", tid) == text, r.stdout)
r = sh(block("Record the result and end"), result=esc(text), next_status="Done", task_id=tid, claim_id="c")
check("result: the text arrives as it was given, and 1 is printed", r.stdout.strip() == "1" and one("SELECT agent_output FROM tasks WHERE id=?", tid) == text, r.stdout + r.stderr)
cmds = re.findall(r"^bash .*?^WAGGLE_SQL$", doc.split("## On Completion Template")[1].split("## Task Field Mapping")[0], re.S | re.M)
check("completion template: two commands", len(cmds) == 2, len(cmds))
for cmd, col in zip(cmds, ("agent_output", "error_message")):
    hold(); r = sh(cmd, result=esc(text), error=esc(text), task_id=tid, claim_id="c")
    check(f"completion template: {col} arrives as it was given", one(f"SELECT {col} FROM tasks WHERE id=?", tid) == text, r.stdout + r.stderr)
hold(); sql = f"UPDATE tasks SET agent_output = '{'x' * 300000}' WHERE id = '{tid}';"
r = subprocess.run(["bash", f"{skill}/scripts/turso-exec.sh", "-"], input=sql, env=env, capture_output=True, text=True)
check("a very long result is written", one("SELECT length(agent_output) FROM tasks WHERE id=?", tid) == 300000, r.stderr[-200:])
sys.exit(1 if failed else 0)
PYS
[ $? -eq 0 ] && ok "shell commands of SKILL.md" || no "shell commands of SKILL.md" "see above"

echo "---"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
