"""Shared helpers for the eval tooling (stdlib only)."""
import json
import os
import re

# Plugins whose evals use the invariants/ + fixtures/ layout, relative to the repository root.
EVAL_PLUGINS = ["core", "providers/notion"]
BUILD_DIR = "eval-build"


def read_frontmatter(path):
    """Parse the simple YAML front matter the eval files use: `key: value` and flow lists."""
    with open(path, encoding="utf-8") as f:
        text = f.read()
    if not text.startswith("---\n"):
        return {}, text
    end = text.find("\n---", 4)
    if end < 0:
        raise ValueError(f"{path}: front matter is not closed")
    meta = {}
    for line in text[4:end].splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        m = re.match(r"^([A-Za-z_][\w-]*):\s*(.*)$", line)
        if not m:
            raise ValueError(f"{path}: cannot parse front matter line: {line!r}")
        if m.group(2)[:1] not in ("'", '"', "[", "{") and re.search(r":(\s|$)", m.group(2)):
            # `claude plugin eval` reads real YAML, where this line is an error and the case never runs
            raise ValueError(f"{path}: quote the value, or drop its colon: {line!r}")
        meta[m.group(1)] = parse_scalar(m.group(2))
    return meta, text[end + 4:].lstrip("\n")


def parse_scalar(raw):
    raw = raw.strip()
    if raw.startswith("[") and raw.endswith("]"):
        inner = raw[1:-1].strip()
        if not inner:
            return []
        return [parse_scalar(x) for x in split_list(inner)]
    if len(raw) >= 2 and raw[0] == raw[-1] and raw[0] in "'\"":
        return raw[1:-1]
    if re.fullmatch(r"-?\d+", raw):
        return int(raw)
    if re.fullmatch(r"-?\d+\.\d+", raw):
        return float(raw)
    if raw in ("true", "false"):
        return raw == "true"
    return raw


def split_list(inner):
    items, cur, quote = [], "", None
    for ch in inner:
        if quote:
            cur += ch
            if ch == quote:
                quote = None
        elif ch in "'\"":
            quote = ch
            cur += ch
        elif ch == ",":
            items.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        items.append(cur.strip())
    return items


def plugin_version(tree, plugin):
    with open(os.path.join(tree, plugin, ".claude-plugin", "plugin.json"), encoding="utf-8") as f:
        return json.load(f)["version"]


def version_key(v):
    """'v6.0' / '6.0.1' -> (6, 0). Fixture directories are named by major.minor."""
    m = re.match(r"^v?(\d+)\.(\d+)", v)
    if not m:
        raise ValueError(f"not a version: {v}")
    return int(m.group(1)), int(m.group(2))


def semver(v):
    """'6.1' / 'v6.1.2' -> (6, 1, 0) / (6, 1, 2)."""
    m = re.match(r"^v?(\d+)(?:\.(\d+))?(?:\.(\d+))?", v)
    if not m:
        raise ValueError(f"not a version: {v}")
    return tuple(int(x or 0) for x in m.groups())


def fixture_versions(evals_dir):
    root = os.path.join(evals_dir, "fixtures")
    if not os.path.isdir(root):
        return []
    vs = [d for d in os.listdir(root) if re.match(r"^v\d+\.\d+$", d)]
    return sorted(vs, key=version_key)


def pick_fixture(evals_dir, case, version):
    """Newest fixtures/vX.Y/<case> whose X.Y is <= the plugin version, or None."""
    want = version_key(version)
    best = None
    for v in fixture_versions(evals_dir):
        if version_key(v) <= want and os.path.isfile(os.path.join(evals_dir, "fixtures", v, case, "prompt.md")):
            best = v
    return best


def pick_suite_mocks(evals_dir, version):
    want = version_key(version)
    best = None
    for v in fixture_versions(evals_dir):
        if version_key(v) <= want and os.path.isdir(os.path.join(evals_dir, "fixtures", v, "mocks")):
            best = v
    return best


def invariant_cases(evals_dir):
    root = os.path.join(evals_dir, "invariants")
    if not os.path.isdir(root):
        return []
    return sorted(d for d in os.listdir(root) if os.path.isdir(os.path.join(root, d, "graders")))


def read_changes(path):
    """changes.tsv rows: id <TAB> kind <TAB> version <TAB> reason. id is <case> or <case>/<grader>."""
    rows = []
    if not os.path.isfile(path):
        return rows
    with open(path, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) != 4 or not all(p.strip() for p in parts):
                raise ValueError(f"{path}:{n}: expected 4 tab-separated fields: id, kind, version, reason")
            rows.append({"id": parts[0], "kind": parts[1], "version": parts[2], "reason": parts[3], "line": n})
    return rows
