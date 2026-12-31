#!/usr/bin/env python3
"""Tests for waggle-bell.py: a real SQLite board behind a local HTTP server, and small programs as agents."""
import contextlib, io, subprocess, http.server, importlib.util, json, os, pathlib, re, sqlite3, sys, tempfile, threading, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("bell", os.path.join(HERE, "../skills/waking-agents/scripts/waggle-bell.py"))
bell = importlib.util.module_from_spec(spec); spec.loader.exec_module(bell)
DB = None


class Pipeline(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_POST(self):
        body, out, c = json.loads(self.rfile.read(int(self.headers["Content-Length"]))), [], sqlite3.connect(DB)
        for q in body["requests"]:
            if q["type"] != "execute": continue
            try:
                rows = [[{"type": "text", "value": v} for v in r] for r in c.execute(q["stmt"]["sql"])]
                out.append({"type": "ok", "response": {"result": {"rows": rows}}})
            except sqlite3.Error as e:
                out.append({"type": "error", "error": {"message": str(e)}})
        c.close(); data = json.dumps({"results": out}).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(data))); self.end_headers(); self.wfile.write(data)


class BellTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Pipeline)
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()
        os.environ["TURSO_URL"] = f"http://127.0.0.1:{cls.server.server_port}"; os.environ["TURSO_AUTH_TOKEN"] = "secret-token"

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown(); cls.server.server_close()

    def setUp(self):
        global DB
        self.tmp = tempfile.TemporaryDirectory(); self.dir = self.tmp.name; DB = os.path.join(self.dir, "b.db")
        self.sql("CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT, status TEXT, executor TEXT DEFAULT 'ai', assignee TEXT DEFAULT '[]', issuer TEXT, claimed_by TEXT, lease_until TEXT, dispatched_at TEXT, updated_at TEXT DEFAULT '1')")
        self.sql("CREATE TABLE task_dependencies (task_id TEXT, blocked_by_id TEXT)")
        self.lines = []

    def tearDown(self): self.tmp.cleanup()

    def sql(self, q, *a):
        c = sqlite3.connect(DB); c.execute(q, a); c.commit(); c.close()

    def task(self, tid, status="Ready", to="codex", **kw):
        kw = {"id": tid, "title": "T " + tid, "status": status, "assignee": json.dumps([to]), **kw}
        self.sql(f"INSERT INTO tasks ({','.join(kw)}) VALUES ({','.join('?' * len(kw))})", *kw.values())

    def bell(self, code="import sys;print(sys.argv[1])", names=("codex",), **cfg):
        agents = {n: {"command": [sys.executable, "-c", code, "{prompt}"]} for n in names}
        return bell.Bell({"agents": agents, **cfg}, os.path.join(self.dir, "c.json"), show=lambda m, **k: self.lines.append(m))

    def finish(self, b):
        for p in b.running.values(): p.wait(20)
        b.reap()

    def test_wakes_only_the_receiver_and_never_passes_task_text(self):
        self.task("a", title="$(evil) title"); b = self.bell(names=("codex", "codex-2")); b.look()
        self.assertEqual(list(b.running), ["codex"]); self.finish(b)
        log = "".join(pathlib.Path(b.logs, f).read_text() for f in os.listdir(b.logs))
        self.assertIn("Your name on the board is codex.", log); self.assertNotIn("evil", log)

    def test_waiting_task_wakes_nobody_until_its_blocker_is_done(self):
        self.task("a", "In Progress", to="x"); self.task("b"); self.sql("INSERT INTO task_dependencies VALUES ('b','a')")
        b = self.bell(); b.look(); self.assertEqual(b.running, {})
        self.sql("UPDATE tasks SET status='Done' WHERE id='a'"); b.look(); self.assertIn("codex", b.running); self.finish(b)

    def test_issuer_is_woken_when_its_task_comes_back(self):
        self.task("a", "In Review", to="codex", issuer="claude"); self.task("b", "Blocked", to="codex", issuer="claude")
        self.assertEqual(len(bell.waiting(["claude"])["claude"]), 2)

    def test_human_task_and_live_lease_wake_nobody_expired_lease_does(self):
        self.task("h", executor="human"); self.task("l", "In Progress", lease_until="2999-01-01T00:00:00Z")
        self.assertEqual(bell.waiting(["codex"])["codex"], {})
        self.task("e", "In Progress", lease_until="2000-01-01T00:00:00Z"); self.assertEqual(len(bell.waiting(["codex"])["codex"]), 1)

    def test_one_run_at_a_time(self):
        self.task("a"); b = self.bell("import time;time.sleep(1.5)"); b.look(); first = b.running["codex"]
        self.task("b"); b.look(); self.assertIs(b.running["codex"], first); self.finish(b)

    TAKE_ONE = "import sqlite3;c=sqlite3.connect({db!r});c.execute(\"UPDATE tasks SET status='Done' WHERE id=(SELECT min(id) FROM tasks WHERE status='Ready')\");c.commit()"

    def rounds(self, b, n):
        for _ in range(n): b.look(); self.finish(b)

    def test_unanswered_task_is_retried_later_then_left_until_something_changes(self):
        self.task("a"); b = self.bell("pass", tries=2, retry_minutes=5); self.rounds(b, 2)
        self.assertEqual(len(b.state["codex"]["starts"]), 1)  # too soon
        b.state["codex"]["next"] = 0; self.rounds(b, 1); self.assertEqual(len(b.state["codex"]["starts"]), 2)
        b.look(); b.state["codex"]["next"] = 0; self.rounds(b, 3); self.assertEqual(len(b.state["codex"]["starts"]), 2)
        self.assertEqual(sum("not again until" in l for l in self.lines), 1)
        self.sql("UPDATE tasks SET updated_at='2'"); self.rounds(b, 1); self.assertEqual(len(b.state["codex"]["starts"]), 3)

    def test_new_task_gets_all_its_tries_although_an_old_one_used_them_up(self):
        self.task("old"); b = self.bell("pass", tries=2)
        for _ in range(3): self.rounds(b, 1); b.state["codex"]["next"] = 0
        self.assertEqual(len(b.state["codex"]["starts"]), 2)
        self.task("new")
        for _ in range(4): self.rounds(b, 1); b.state["codex"]["next"] = 0
        self.assertEqual(len(b.state["codex"]["starts"]), 4)

    def test_task_that_came_and_went_during_the_hourly_wait_gives_no_new_tries(self):
        self.task("old"); b = self.bell("pass", tries=1, max_per_hour=1); self.rounds(b, 2)
        self.task("new"); self.rounds(b, 1); self.sql("DELETE FROM tasks WHERE id='new'"); self.rounds(b, 1)
        b.state["codex"]["starts"] = []; b.state["codex"]["next"] = 0; self.rounds(b, 1)
        self.assertEqual(b.state["codex"]["starts"], [])

    def test_start_that_failed_uses_up_no_tries_and_stays_within_the_hourly_limit(self):
        self.task("a"); b = self.bell("pass", tries=1, max_per_hour=3); logs = b.logs
        b.logs = os.path.join(self.dir, "c.json.state", "x")  # below a file: no log can be opened
        pathlib.Path(self.dir, "c.json.state").touch(); self.rounds(b, 2); self.assertEqual(b.state["codex"]["fails"], 0)
        self.assertEqual(sum("could not start" in l for l in self.lines), 2)
        b.logs = logs; b.look(); self.assertIn("codex", b.running); self.finish(b)
        self.assertEqual(len(b.state["codex"]["starts"]), 3)

    def test_worker_that_takes_one_task_per_start_empties_a_long_queue(self):
        for i in range(5): self.task(f"t{i}")
        b = self.bell(self.TAKE_ONE.format(db=DB), tries=2); self.rounds(b, 6)
        c = sqlite3.connect(DB); left = c.execute("SELECT count(*) FROM tasks WHERE status<>'Done'").fetchone()[0]; c.close()
        self.assertEqual(left, 0); self.assertEqual(len(b.state["codex"]["starts"]), 5)

    def test_agent_that_did_a_task_posted_after_it_was_woken_did_not_do_nothing(self):
        self.task("first"); b = self.bell("pass"); b.look()
        self.task("late", "Done", dispatched_at="2026-01-01T00:00:01Z"); self.finish(b); b.look()
        self.assertEqual(b.state["codex"]["fails"], 0); self.assertIn("codex", b.running); self.finish(b)
        b.look(); self.assertEqual(b.state["codex"]["fails"], 1); self.assertEqual(b.running, {})  # nothing taken this time

    def test_work_of_another_assignee_does_not_count_for_an_idle_agent(self):
        self.task("a"); b = self.bell("pass", tries=1); self.rounds(b, 1)
        self.task("shared", "Done", assignee='["codex","peer"]', dispatched_at="2026-01-01T00:00:01Z")
        self.rounds(b, 2); self.assertEqual(len(b.state["codex"]["starts"]), 1)

    def test_one_agent_does_not_use_up_the_tries_of_another(self):
        self.task("a", assignee='["x","y"]'); b = self.bell("pass", names=("x", "y"), tries=1); self.rounds(b, 1)
        self.assertEqual([len(b.state[n]["starts"]) for n in ("x", "y")], [1, 1])

    def test_limits_hold_across_runs(self):
        self.task("a")
        for _ in range(3): self.rounds(self.bell("pass", tries=1), 1)
        self.assertEqual(len(self.bell().state["codex"]["starts"]), 1)

    def test_time_limit_and_hourly_limit(self):
        self.task("a"); b = self.bell("import time;time.sleep(60)", max_per_hour=1); b.cfg["agents"]["codex"]["minutes"] = 0.01
        t = time.time(); b.look(); self.finish(b); self.assertLess(time.time() - t, 20); self.assertEqual(b.running, {})
        self.assertIn("over its time limit", self.lines[-1])
        self.task("b"); b.look(); self.assertEqual(b.running, {})

    def test_agent_that_cannot_be_ended_keeps_its_lock(self):
        class Stuck:
            pid, waits = 0, []
            def __init__(self, *a, **k): pass
            def kill(self): raise PermissionError(5, "Access is denied")
            def wait(self, t=None):
                self.waits.append(t)
                if t is not None: raise subprocess.TimeoutExpired("x", t)
                assert bell.hold(lock) is None  # not ended yet: nobody else may start
        def refuse(*a, **k): raise PermissionError(5, "Access is denied")
        lock = os.path.join(self.dir, "l"); real = bell.subprocess; pg = getattr(os, "killpg", None)
        fake = type("S", (), {k: getattr(real, k) for k in ("DEVNULL", "TimeoutExpired", "SubprocessError")}); fake.Popen = Stuck; fake.run = refuse
        bell.subprocess = fake; os.killpg = refuse
        try:
            with contextlib.redirect_stdout(io.StringIO()): self.assertEqual(bell.guard(lock, "0.001", ["x"]), bell.OVER)
        finally:
            bell.subprocess = real
            if pg: os.killpg = pg
            else: del os.killpg
        self.assertEqual(Stuck.waits[-1], None)

    def cli(self, code, *mode, **cfg):
        path = os.path.join(self.dir, "c.json"); minutes = cfg.pop("minutes", 1)
        pathlib.Path(path).write_text(json.dumps({"every": 1, **cfg, "agents": {"codex": {"command": [sys.executable, "-c", code], "minutes": minutes}}}))
        return subprocess.Popen([sys.executable, bell.__file__, path, *mode], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

    def until(self, true):
        end = time.time() + 15
        while not true():
            self.assertLess(time.time(), end); time.sleep(0.05)

    def test_time_limit_and_one_run_at_a_time_outlive_a_bell_that_was_killed(self):
        self.task("a"); mark = os.path.join(self.dir, "started")
        b = self.cli(f"import time;open({mark!r},'a').write('x');time.sleep(60)", minutes=0.08)
        self.until(lambda: os.path.exists(mark)); b.kill(); b.communicate()
        self.sql("UPDATE tasks SET updated_at='2'"); again = self.bell(); again.look()
        self.assertEqual(again.running, {}); self.assertIn("still working", self.lines[-1])
        t = time.time(); self.until(lambda: not again.busy("codex")); self.assertLess(time.time() - t, 12)
        again.look(); self.assertIn("codex", again.running); self.finish(again)

    def test_second_bell_ends_and_the_counts_stay(self):
        self.task("a"); first = self.cli("import time;time.sleep(3)", max_per_hour=2); state = os.path.join(self.dir, "c.json.state")
        self.until(lambda: os.path.exists(state)); before = pathlib.Path(state).read_text()
        out, _ = self.cli("pass", "--once", max_per_hour=2).communicate(timeout=20); self.assertIn("another bell", out)
        self.assertEqual(json.loads(before)["codex"]["starts"], json.loads(pathlib.Path(state).read_text())["codex"]["starts"])
        pathlib.Path(self.dir, "c.json.stop").touch(); out, _ = first.communicate(timeout=20); self.assertIn("stopped", out)

    def test_check_says_in_one_line_that_the_board_cannot_be_read(self):
        path = os.path.join(self.dir, "c.json"); pathlib.Path(path).write_text(json.dumps({"agents": {"codex": {"command": [sys.executable]}}}))
        self.sql("DROP TABLE tasks"); out = io.StringIO()
        with contextlib.redirect_stdout(out): code = bell.main(["x", path, "--check"])
        self.assertEqual(code, 1); self.assertRegex(out.getvalue(), r"^\S+ could not read the board: .*no such table.*\n$")

    def test_check_shows_a_held_task_and_the_bell_wakes_nobody_for_it(self):
        path = os.path.join(self.dir, "c.json"); pathlib.Path(path).write_text(json.dumps({"agents": {"codex": {"command": [sys.executable]}, "codex-2": {"command": [sys.executable]}}}))
        self.task("l", "In Progress", lease_until="2999-01-01T00:00:00Z"); self.task("n", "In Progress"); self.task("h", "In Progress", executor="human")
        self.task("e", "In Progress", lease_until="2000-01-01T00:00:00Z"); out = io.StringIO()
        with contextlib.redirect_stdout(out): self.assertEqual(bell.main(["x", path, "--check"]), 0)
        self.assertEqual(out.getvalue().splitlines(), ["codex: 1 waiting, 2 held", "  take: T e", "  held until 2999-01-01T00:00:00Z: T l (l)", "  held, no end given: T n (n)", "codex-2: 0 waiting"])
        self.sql("DELETE FROM tasks WHERE id='e'"); b = self.bell(); b.look(); self.assertEqual(b.running, {})

    def test_giving_back_a_task_needs_the_claim_and_the_lease_that_were_seen(self):
        text = pathlib.Path(HERE, "../skills/working-shared-board/SKILL.md").read_text(encoding="utf-8")
        sql = re.search(r"UPDATE tasks SET status = 'Ready', claimed_by = NULL.*?RETURNING id;", text, re.S).group()
        def give_back(tid, claim, lease):
            q = sql.replace("<task_id>", tid).replace("<claimed_by you read>", claim).replace("<lease_until you read>", lease)
            c = sqlite3.connect(DB); n = len(c.execute(q).fetchall()); c.commit(); c.close(); return n
        lease = "2999-01-01T00:00:00Z"; self.task("a", "In Progress", claimed_by="c1", lease_until=lease); self.task("r")
        look = re.search(r"See what is held:.*?```sql\n(.*?)```", text, re.S).group(1)
        c = sqlite3.connect(DB); self.assertEqual([(r[0], r[3], r[5]) for r in c.execute(look)], [("a", "c1", lease)]); c.close()
        self.sql("DELETE FROM tasks WHERE id='r'")
        self.assertEqual(give_back("a", "c2", lease), 0)  # taken by somebody else since
        self.assertEqual(give_back("a", "c1", "2999-01-01T04:00:00Z"), 0)  # renewed since: the holder is at work
        self.task("d", "In Review", claimed_by="c1", lease_until=lease); self.assertEqual(give_back("d", "c1", lease), 0)
        self.assertEqual(bell.waiting(["codex"])["codex"], {}); self.assertEqual(give_back("a", "c1", lease), 1)
        self.assertEqual(list(bell.waiting(["codex"])["codex"].values()), ["take: T a"]); self.assertEqual(give_back("a", "c1", lease), 0)

    def test_waits_between_looks_also_when_every_is_below_one(self):
        path = os.path.join(self.dir, "c.json"); pathlib.Path(path).write_text(json.dumps({"every": 0.5, "agents": {"codex": {"command": [sys.executable]}}}))
        looks = []; look, sleep = bell.Bell.look, bell.time.sleep
        def count(_):
            looks.append(1)
            if len(looks) > 3: raise SystemExit("never waited")
        def stop(_): raise KeyboardInterrupt
        bell.Bell.look, bell.time.sleep = count, stop
        try:
            with contextlib.redirect_stdout(io.StringIO()): bell.main(["x", path])
        finally:
            bell.Bell.look, bell.time.sleep = look, sleep
        self.assertEqual(len(looks), 1)

    def test_token_is_hidden_in_messages(self):
        self.bell().log("x secret-token y"); self.assertNotIn("secret-token", self.lines[0])

    def test_bad_files_are_refused(self):
        path = os.path.join(self.dir, "x.json")
        for bad in ({}, {"agents": {}}, {"agents": {"a'b": {"command": [sys.executable]}}}, {"agents": {"a": {"command": "ls"}}}, {"agents": {"a": {"command": ["no-such-program-x"]}}},
                    {"agents": {"a": {"command": [sys.executable], "minutes": "60"}}}, {"agents": {"a": {"command": [sys.executable]}}, "every": 0}):
            with open(path, "w") as f: json.dump(bad, f)
            with self.assertRaises(ValueError): bell.load(path)


if __name__ == "__main__":
    unittest.main()
