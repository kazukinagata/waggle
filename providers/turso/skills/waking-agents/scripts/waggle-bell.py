#!/usr/bin/env python3
"""waggle-bell: wakes the AI agents that have something to do on a shared Turso board.

Posting a task is the whole call: nobody has to know how the receiver is started. Each agent is registered once,
in a local file, with the command that starts it. Needs Python 3.8+, TURSO_URL and TURSO_AUTH_TOKEN.

    python waggle-bell.py waggle-bell.json           look every few seconds until stopped
    python waggle-bell.py waggle-bell.json --once    look once, wake who has work, wait for them, and end
    python waggle-bell.py waggle-bell.json --check   show who would be woken, start nothing

Stop it with Ctrl+C or by creating the file <config>.stop. An agent that is working is left to finish.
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
WHERE issuer = '{name}' AND executor IN {ai} AND status IN ('In Review','Blocked')"""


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
    return cfg


def waiting(names):
    """What each agent has to do now: {name: {key: title}}. The key changes when the task changes."""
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
        found[name] = {f"{kind} {tid} {changed}": f"{kind}: {title}" for kind, tid, title, changed in rows}
    return found


class Bell:
    def __init__(self, cfg, path, show=print):
        self.cfg, self.show = cfg, show
        self.logs = os.path.join(os.path.dirname(os.path.abspath(path)), "waggle-bell-logs")
        self.running, self.tries, self.again, self.starts, self.muted = {}, {}, {}, {}, set()

    def log(self, msg):
        for secret in (os.environ.get("TURSO_AUTH_TOKEN"), os.environ.get("TURSO_URL")):
            if secret:
                msg = msg.replace(secret, "<hidden>")
        self.show(time.strftime("%H:%M:%S ") + msg, flush=True)

    def count(self, todo):
        for key in todo:
            self.tries[key] = self.tries.get(key, 0) + 1
            self.again[key] = time.time() + 60 * self.cfg.get("retry_minutes", 5) * self.tries[key]

    def start(self, name, todo):
        a = self.cfg["agents"][name]
        prompt = a.get("prompt", PROMPT).replace("{name}", name)
        # The prompt never carries a task's text: whoever can write to the board must not choose what is run here.
        cmd = [c.replace("{prompt}", prompt) for c in a["command"]]
        cmd[0] = shutil.which(cmd[0]) or cmd[0]
        os.makedirs(self.logs, exist_ok=True)
        out = open(os.path.join(self.logs, f"{name}-{time.strftime('%Y%m%d-%H%M%S')}.log"), "ab")
        try:
            p = subprocess.Popen(cmd, cwd=os.path.expanduser(a["cwd"]) if a.get("cwd") else None, stdin=subprocess.DEVNULL,
                                 stdout=out, stderr=subprocess.STDOUT, start_new_session=os.name != "nt")
        finally:
            out.close()
        self.count(todo)
        self.starts.setdefault(name, []).append(time.time())
        self.running[name] = (p, time.time() + 60 * a.get("minutes", 60))
        self.log(f"woke {name} ({len(todo)} waiting; {next(iter(todo.values()))})")

    def reap(self):
        for name, (p, end) in list(self.running.items()):
            if p.poll() is None and time.time() > end:
                self.log(f"{name} is over its time limit, ending it")
                if os.name == "nt":
                    subprocess.run(["taskkill", "/T", "/F", "/PID", str(p.pid)], capture_output=True)
                else:
                    os.killpg(p.pid, 9)
                p.wait()
            if p.poll() is not None:
                self.log(f"{name} ended, exit code {p.returncode}")
                del self.running[name]

    def look(self):
        """Wake every agent that has something new to do and is not already working."""
        self.reap()
        for name, todo in waiting(list(self.cfg["agents"])).items():
            if name in self.running or not todo:
                continue
            fresh = {k: t for k, t in todo.items() if self.tries.get(k, 0) < self.cfg.get("tries", 3)}
            given_up = todo.keys() - fresh.keys() - self.muted
            fresh = {k: t for k, t in fresh.items() if time.time() >= self.again.get(k, 0)}
            for key in given_up:
                self.muted.add(key)
                self.log(f"{name} was woken {self.tries[key]} times and did not act on it, not again until it changes: {todo[key]}")
            recent = [t for t in self.starts.get(name, []) if t > time.time() - 3600]
            if fresh and len(recent) < self.cfg.get("max_per_hour", 12):
                try:
                    self.start(name, fresh)
                except OSError as e:
                    self.count(fresh)
                    self.log(f"could not start {name}: {e}")


def main(argv):
    if len(argv) < 2 or (len(argv) > 2 and argv[2] not in ("--once", "--check")):
        print(__doc__); return 2
    missing = [v for v in ("TURSO_URL", "TURSO_AUTH_TOKEN") if not os.environ.get(v)]
    if missing:
        print("Error: not set in the environment: " + ", ".join(missing), file=sys.stderr); return 1
    try:
        cfg = load(argv[1])
    except (OSError, ValueError) as e:
        print(f"Error in {argv[1]}: {e}", file=sys.stderr); return 1
    bell, mode, stop, broken = Bell(cfg, argv[1]), (argv[2] if len(argv) > 2 else ""), argv[1] + ".stop", None
    if mode == "--check":
        for name, todo in waiting(list(cfg["agents"])).items():
            print(f"{name}: {len(todo)} waiting" + "".join("\n  " + t for t in todo.values()))
        return 0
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
            for _ in range(int(cfg.get("every", 20))):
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
