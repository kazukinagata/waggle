#!/usr/bin/env python3
"""Compare two eval summaries by invariant id and print a Markdown table.

  compare.py <base-summary.json> <candidate-summary.json> [--repo <root>]

Verdicts, per grader id <plugin>/<case>/<grader>:
  same         passed every completed run on both sides
  regression   passed every run on the base, not on the candidate, and no changes.tsv row covers it
  changed      differs, and a changes.tsv row of kind `changed` covers it
  removed      gone from the candidate, and a changes.tsv row of kind `removed` covers it
  unstable     the base did not pass every run: not a release gate until the base is fixed
  incomplete   either side did not complete every run of the case (infrastructure, not behaviour)
  added        a new id that the base does not have

A changes.tsv row covers an id only when its version is above the base's plugin version and at or below
the candidate's, so a waiver recorded for one release does not hide a later regression.

Both summaries are built from the candidate's invariants, so a grader deleted by the candidate would vanish
from both. Ids recorded in a committed baseline (evals/baselines/*.json) for the base commit are therefore
added to the base side: deleting one of those needs a `removed` row.

Exits 1 when any regression or incomplete row is present, or when either summary is marked incomplete.
"""
import argparse
import glob
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common  # noqa: E402


def plugin_of(gid):
    for p in sorted(common.EVAL_PLUGINS, key=len, reverse=True):
        if gid.startswith(p + "/"):
            return p
    return gid.split("/", 1)[0]


def load_changes(repo):
    rows = {}
    for plugin in common.EVAL_PLUGINS:
        for row in common.read_changes(os.path.join(repo, plugin, "evals", "changes.tsv")):
            rows.setdefault(f"{plugin}/{row['id']}", []).append(row)
    return rows


def covering(changes, gid, base, cand):
    plugin = plugin_of(gid)
    try:
        lo = common.semver(base["plugins"][plugin]["version"])
        hi = common.semver(cand["plugins"][plugin]["version"])
    except (KeyError, ValueError):
        return None
    for key in (gid, gid.rsplit("/", 1)[0]):
        for row in changes.get(key, []):
            if lo < common.semver(row["version"]) <= hi:
                return row
    return None


def committed_base(repo, ref):
    for path in glob.glob(os.path.join(repo, "evals", "baselines", "*.json")):
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        if data.get("ref") == ref:
            return data
    return None


def grader_rows(summary):
    out = {}
    for key, c in summary["cases"].items():
        gs = c.get("graders") or {}
        if not gs:
            out[f"{key}/*"] = (c, None)
        for g, v in gs.items():
            out[f"{key}/{g}"] = (c, v)
    return out


def complete(c, v):
    return c is not None and c.get("status") == "complete" and v is not None and v["of"] > 0


def fmt(c, v):
    if c is None:
        return "-"
    if c.get("status") != "complete" and (v is None or v["of"] == 0):
        return c.get("status", "-")
    s = f"{v['passed']}/{v['of']}" if v else "-"
    return s if c.get("status") == "complete" else f"{s} ({c['status']})"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("base")
    ap.add_argument("candidate")
    ap.add_argument("--repo", default=".")
    args = ap.parse_args()
    with open(args.base, encoding="utf-8") as f:
        base = json.load(f)
    with open(args.candidate, encoding="utf-8") as f:
        cand = json.load(f)
    changes = load_changes(args.repo)
    bg, cg = grader_rows(base), grader_rows(cand)
    recorded = committed_base(args.repo, base.get("ref"))
    if recorded:
        for gid, entry in grader_rows(recorded).items():
            bg.setdefault(gid, entry)

    rows, bad = [], 0
    for gid in sorted(set(bg) | set(cg)):
        bc, bv = bg.get(gid, (None, None))
        cc, cv = cg.get(gid, (None, None))
        row = covering(changes, gid, base, cand)
        if gid not in bg:
            verdict = "added" if complete(cc, cv) else "incomplete"
        elif not complete(bc, bv):
            verdict = "incomplete"
        elif bv["passed"] < bv["of"]:
            verdict = "unstable"
        elif gid not in cg:
            verdict = "removed" if row and row["kind"] == "removed" else "regression"
        elif not complete(cc, cv):
            verdict = "incomplete"
        elif cv["passed"] == cv["of"]:
            verdict = "same"
        else:
            verdict = "changed" if row and row["kind"] == "changed" else "regression"
        if verdict in ("regression", "incomplete"):
            bad += 1
        note = f"changes.tsv ({row['version']}): {row['reason']}" if row and verdict in ("changed", "removed") else ""
        rows.append((gid, fmt(bc, bv), fmt(cc, cv), verdict, note))

    print(f"Base `{base['ref']}` vs candidate `{cand['ref']}` "
          f"(model {cand.get('model')}, {cand.get('runs_per_case')} runs per case)\n")
    for name, s in (("base", base), ("candidate", cand)):
        if s.get("incomplete"):
            print(f"**The {name} run is incomplete** (a case was skipped, errored or hit the cost ceiling).\n")
            bad += 1
    print("| Invariant | Base | Candidate | Verdict | Note |")
    print("|---|---|---|---|---|")
    for r in rows:
        print("| `%s` | %s | %s | %s | %s |" % r)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
