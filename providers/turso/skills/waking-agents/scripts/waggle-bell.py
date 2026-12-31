#!/usr/bin/env python3
"""waggle-bell: wakes the AI agents that have something to do on a shared Turso board.

Posting a task is the whole call: nobody has to know how the receiver is started. Each agent is registered once,
in a local file, with the command that starts it. Needs Python 3.8+, TURSO_URL and TURSO_AUTH_TOKEN.

    python waggle-bell.py waggle-bell.json           look every few seconds until stopped
    python waggle-bell.py waggle-bell.json --once    look once, wake who has work, wait for them, and end
    python waggle-bell.py waggle-bell.json --check   show what waits for whom and why, and what is held; start nothing

Stop it with Ctrl+C or by creating the file <config>.stop. An agent that is working is left to finish.
One bell at a time works with a file: a second one would undo the first one's counts, and says so and ends.
"""
import json, os, re, shutil, subprocess, sys, time, urllib.request

PROMPT = "Check the shared board. Your name on the board is {name}."
AI = "('ai','cli','claude-code','claude-desktop','cowork')"
# An agent is woken for a task it can take, and for a task it posted that came back to it.
SQL = """SELECT 'take', id, title, updated_at FROM tasks
WHERE executor IN {ai} AND instr(assignee, '"{name}"') > 0
  AND (status = 'Ready' OR (status = 'In Progress' AND datetime(lease_until) < datetime('now')))
  AND NOT EXISTS (SELECT 1 FROM task_dependencies d JOIN tasks b ON b.id = d.blocked_by_id WHERE d.task_id = tasks.id AND b.status IS NOT 'Done')
UNION ALL
SELECT 'answer', id, title, updated_at FROM tasks
WHERE issuer = '{name}' AND executor IN {ai} AND status IN ('In Review','Blocked')
UNION ALL
SELECT 'taken', '', '', max(dispatched_at) FROM tasks WHERE replace(assignee, ' ', '') = '["{name}"]'
UNION ALL
SELECT 'held', id, title, lease_until FROM tasks
WHERE executor IN {ai} AND instr(assignee, '"{name}"') > 0
  AND status = 'In Progress' AND coalesce(datetime(lease_until) >= datetime('now'), 1)"""


def hold(path):
    """Take the lock on a file, or return None. The system frees it when this process ends, however it ends."""
    f = open(path, "a+b")
    try:
        if os.name == "nt":
            import msvcrt
            f.seek(0); msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return f
    except OSError:
        f.close()
        return None


OVER, BUSY = 124, 125


def guard(lock, minutes, cmd):
    """Runs beside one agent: ends it at its time limit and holds its lock while it works, also when the bell is gone."""
    for _ in range(20):  # somebody may just be looking whether it is free
        held = hold(lock)
        if held: break
        time.sleep(0.1)
    else:
        return BUSY
    p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, start_new_session=os.name != "nt")
    try:
        return p.wait(60 * float(minutes))
    except subprocess.TimeoutExpired:
        pass
    try:
        if os.name == "nt":
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(p.pid)], stdout=subprocess.DEVNULL, timeout=10, check=True)
        else:
            os.killpg(p.pid, 9)
    except (OSError, subprocess.SubprocessError):
        print("waggle-bell: programs the agent started may still be running", flush=True)
        try:
            p.kill()
        except OSError:
            pass
    p.wait()  # one that cannot be ended keeps its lock, so no second one is started
    return OVER


def number(d, key, where=""):
    v = d.get(key, 1)
    if isinstance(v, bool) or not isinstance(v, (int, float)) or not 0 < v < 1e6:
        raise ValueError(f'{where}"{key}" must be a number above 0, without quotes')


def load(path):
    with open(path, encoding="utf-8-sig") as f:
        cfg = json.load(f)
    if not isinstance(cfg.get("agents"), dict) or not cfg["agents"]:
        raise ValueError('"agents" must name at least one agent')
    for name, a in cfg["agents"].items():
        if not re.fullmatch(r"[A-Za-z0-9._@-]+", name):
            raise ValueError(f"agent name {name!r}: use letters, digits and . _ @ - only")
        cmd = a.get("command")
        if not isinstance(cmd, list) or not cmd or not all(isinstance(c, str) for c in cmd):
            raise ValueError(f'{name}: "command" must be a list of strings')
        if not shutil.which(cmd[0]):
            raise ValueError(f"{name}: {cmd[0]} was not found")
        if a.get("cwd") and not os.path.isdir(os.path.expanduser(a["cwd"])):
            raise ValueError(f'{name}: the folder in "cwd" does not exist')
        number(a, "minutes", name + ": ")
    for key in ("every", "tries", "retry_minutes", "max_per_hour"):
        number(cfg, key)
    return cfg


def waiting(names, taken=None, held=None):
    """What each agent has to do now: {name: {key: title}}. The key changes when the task changes.
    When a dict is passed as taken, it gets the time at which a task for that agent alone was last taken: who took a task
    with several assignees is not on the board, and one agent's work must not count for another.
    When a dict is passed as held, it gets what nobody can take now because an agent holds it. That is never a reason to
    wake anyone, and the board does not know whether the holder still works."""
    url = os.environ["TURSO_URL"].replace("libsql://", "https://", 1).rstrip("/") + "/v2/pipeline"
    reqs = [{"type": "execute", "stmt": {"sql": SQL.format(ai=AI, name=n)}} for n in names]
    req = urllib.request.Request(url, json.dumps({"requests": reqs + [{"type": "close"}]}).encode(),
                                 {"Authorization": "Bearer " + os.environ["TURSO_AUTH_TOKEN"], "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=20) as r:
        results = json.load(r)["results"]
    found = {}
    for name, res in zip(names, results):
        if res["type"] != "ok":
            raise RuntimeError(res["error"].get("message", "SQL error"))
        rows = [[c.get("value") for c in row] for row in res["response"]["result"]["rows"]]
        found[name] = {f"{kind} {tid} {changed}": f"{kind}: {title}" for kind, tid, title, changed in rows if kind in ("take", "answer")}
        if taken is not None:
            taken[name] = next(changed for kind, _, _, changed in rows if kind == "taken")
        if held is not None:
            held[name] = [("held until " + until if until else "held, no end given") + f": {title} ({tid})" for kind, tid, title, until in rows if kind == "held"]
    return found


class Bell:
    """What is kept per agent, also between runs of this program, in <config>.state:
    seen   what waited when it was last started
    taken  when a task for it alone had last been taken at that time
    judged whether that start was compared with what waits now
    fails  starts in a row after which everything it was woken for still waited, unchanged, and no other task for it alone was taken;
           back to 0 when it is started for something new
    next   when it may be started again after such a start
    starts times of the starts in the last hour"""

    def __init__(self, cfg, path, show=print):
        self.cfg, self.show, self.running, self.said, self.taken = cfg, show, {}, {}, {}
        self.logs = os.path.join(os.path.dirname(os.path.abspath(path)), "waggle-bell-logs")
        self.path, self.file = path, path + ".state"
        try:
            with open(self.file, encoding="utf-8") as f:
                self.state = json.load(f)
        except (OSError, ValueError):
            self.state = {}

    def save(self):
        with open(self.file + ".new", "w", encoding="utf-8") as f:
            json.dump(self.state, f)
        os.replace(self.file + ".new", self.file)

    def log(self, msg):
        for secret in (os.environ.get("TURSO_AUTH_TOKEN"), os.environ.get("TURSO_URL")):
            if secret:
                msg = msg.replace(secret, "<hidden>")
        self.show(time.strftime("%H:%M:%S ") + msg, flush=True)

    def start(self, name, todo):
        a = self.cfg["agents"][name]
        prompt = a.get("prompt", PROMPT).replace("{name}", name)
        # The prompt never carries a task's text: whoever can write to the board must not choose what is run here.
        cmd = [c.replace("{prompt}", prompt) for c in a["command"]]
        cmd[0] = shutil.which(cmd[0]) or cmd[0]
        os.makedirs(self.logs, exist_ok=True)
        out = open(os.path.join(self.logs, f"{name}-{time.strftime('%Y%m%d-%H%M%S')}.log"), "ab")
        flags = {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP} if os.name == "nt" else {"start_new_session": True}
        cmd = [sys.executable, os.path.abspath(__file__), "--guard", self.lock(name), str(a.get("minutes", 60))] + cmd
        try:
            self.running[name] = subprocess.Popen(cmd, cwd=os.path.expanduser(a["cwd"]) if a.get("cwd") else None,
                                                  stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT, **flags)
        finally:
            out.close()
        self.log(f"woke {name} ({len(todo)} waiting; {next(iter(todo.values()))})")

    def lock(self, name):
        return os.path.abspath(f"{self.path}.{name}.lock")

    def busy(self, name):
        """Is it still working for a bell that is gone?"""
        held = hold(self.lock(name))
        if held: held.close()
        return not held

    def reap(self):
        for name, p in list(self.running.items()):
            if p.poll() is not None:
                self.log(f"{name} " + ("was over its time limit and was ended" if p.returncode == OVER else f"ended, exit code {p.returncode}"))
                del self.running[name]

    def why_not(self, name, todo):
        """None when the agent may be started now, otherwise the reason."""
        if self.busy(name):
            return "is still working"
        st, now = self.state.setdefault(name, {"seen": [], "judged": True, "fails": 0, "next": 0, "starts": []}), time.time()
        if not st["judged"]:
            # It may have taken a task that was posted after it was woken instead of the one it was woken for.
            acted = any(key not in todo for key in st["seen"]) or self.taken.get(name) != st.get("taken")
            st["fails"] = 0 if acted else st["fails"] + 1
            st["next"] = 0 if acted else now + 60 * self.cfg.get("retry_minutes", 5) * st["fails"]
            st["judged"] = True
        st["starts"] = [t for t in st["starts"] if t > now - 3600]
        if all(key in st["seen"] for key in todo):  # a task it was not woken for yet goes ahead of the waits below
            if st["fails"] >= self.cfg.get("tries", 3):
                return f"was started {st['fails']} times and acted on nothing; not again until a task changes or arrives"
            if now < st["next"]:
                return "acted on nothing last time; next try at " + time.strftime("%H:%M:%S", time.localtime(st["next"]))
        if len(st["starts"]) >= self.cfg.get("max_per_hour", 12):
            return "reached its starts per hour"
        return None

    def look(self):
        """Wake every agent that has something to do, is not already working, and is not being left alone."""
        self.reap()
        for name, todo in waiting(list(self.cfg["agents"]), self.taken).items():
            if name in self.running or not todo:
                continue
            why = self.why_not(name, todo)
            if why:
                if self.said.get(name) != why:
                    self.log(f"{name} {why} ({len(todo)} waiting)")
                self.said[name] = why
                continue
            self.said.pop(name, None)
            st = self.state[name]
            before = dict(st)
            if any(key not in st["seen"] for key in todo):  # it is started for something new, which gets all its tries
                st["fails"] = st["next"] = 0
            st["seen"], st["taken"], st["judged"] = list(todo), self.taken.get(name), False
            st["starts"].append(time.time())
            self.save()  # before the start: a crash must not forget it
            try:
                self.start(name, todo)
            except OSError as e:
                self.state[name] = {**before, "starts": st["starts"]}  # nobody was woken; the hourly limit still counts it
                self.log(f"could not start {name}: {e}")
        self.save()


def main(argv):
    if len(argv) < 2 or (argv[1] != "--guard" and len(argv) > 2 and argv[2] not in ("--once", "--check")):
        print(__doc__); return 2
    if argv[1] == "--guard":
        return guard(argv[2], argv[3], argv[4:])
    missing = [v for v in ("TURSO_URL", "TURSO_AUTH_TOKEN") if not os.environ.get(v)]
    if missing:
        print("Error: not set in the environment: " + ", ".join(missing), file=sys.stderr); return 1
    try:
        cfg = load(argv[1])
    except (OSError, ValueError) as e:
        print(f"Error in {argv[1]}: {e}", file=sys.stderr); return 1
    bell, mode, stop, broken = Bell(cfg, argv[1]), (argv[2] if len(argv) > 2 else ""), argv[1] + ".stop", None
    if mode == "--check":
        try:
            held = {}
            found = waiting(list(cfg["agents"]), bell.taken, held)
        except Exception as e:
            bell.log(f"could not read the board: {type(e).__name__}: {e}"); return 1
        for name, todo in found.items():
            why = bell.why_not(name, todo) if todo else None
            print(f"{name}: {len(todo)} waiting" + (f", {len(held[name])} held" if held[name] else "") + (f"; {why}" if why else "")
                  + "".join("\n  " + t for t in [*todo.values(), *held[name]]))
        return 0
    held = hold(argv[1] + ".lock")
    if not held:
        bell.log("another bell already works with this file; ending"); return 0 if mode == "--once" else 1
    bell = Bell(cfg, argv[1])  # read the counts again: the other bell may have just ended
    bell.log(f"watching for {', '.join(cfg['agents'])}")
    try:
        while not os.path.exists(stop):
            try:
                bell.look()
                if broken: bell.log("the board can be read again")
                broken = None
            except Exception as e:
                if str(e) != broken: bell.log(f"could not read the board, will keep trying: {type(e).__name__}: {e}")
                broken = str(e)
            if mode == "--once":
                break
            for _ in range(max(1, round(cfg.get("every", 20)))):
                if os.path.exists(stop): break
                time.sleep(1)
    except KeyboardInterrupt:
        pass
    if bell.running: bell.log("not waking anyone else; waiting for " + ", ".join(bell.running))
    while bell.running:
        time.sleep(0.2); bell.reap()
    bell.log("stopped")
    return 1 if broken and mode == "--once" else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
