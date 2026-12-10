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

Both summaries are built from the candidate's invariants, so a grader deleted or rewritten by the candidate
would change on both sides. A committed baseline (evals/baselines/*.json) for the base commit is therefore
also read, within the plugins and case filter that were run: an id it recorded that the candidate lacks needs
a `removed` row, and a grader whose text differs from the recorded one (by fingerprint), or that the fresh base
run now fails although the baseline passed it, needs a `changed` row.
A case with no fixture at the base version did not exist there, so its graders are `added`.

Exits 1 when any regression or incomplete row is present, or when either summary is marked incomplete.
"""
import argparse
import fnmatch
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


def covering(changes, gid, base, cand, kind):
    plugin = plugin_of(gid)
    try:
        lo = common.semver(base["plugins"][plugin]["version"])
        hi = common.semver(cand["plugins"][plugin]["version"])
    except (KeyError, ValueError):
        return None
    for key in (gid, gid.rsplit("/", 1)[0]):
        for row in changes.get(key, []):
            if row["kind"] == kind and lo < common.semver(row["version"]) <= hi:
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
    """Grader ids of the cases a summary ran. A case with no fixture for that version did not exist there."""
    out = {}
    for key, c in summary["cases"].items():
        if c.get("status") == "no-fixture":
            continue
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
    rec = {}
    recorded = committed_base(args.repo, base.get("ref"))
    if recorded:
        scope = base.get("case_filter") or "*"
        for gid, entry in grader_rows(recorded).items():
            case_key = gid.rsplit("/", 1)[0]
            if plugin_of(gid) in base.get("plugins", {}) and fnmatch.fnmatchcase(case_key.rsplit("/", 1)[1], scope):
                rec[gid] = entry

    rows, bad = [], 0
    for gid in sorted(set(bg) | set(cg) | set(rec)):
        case_key = gid.rsplit("/", 1)[0]
        bc, bv = bg.get(gid, rec.get(gid, (None, None)))
        cc, cv = cg.get(gid, (None, None))
        rc_, rv = rec.get(gid, (None, None))
        changed_row = covering(changes, gid, base, cand, "changed")
        removed_row = covering(changes, gid, base, cand, "removed")
        row = None
        note = ""
        cand_case = cand["cases"].get(case_key) or {}
        base_case = base["cases"].get(case_key) or {}
        if gid not in bg and gid not in rec:
            verdict = "added" if complete(cc, cv) else "incomplete"
        elif base_case.get("status") in ("incomplete", "not-run"):
            # The base did not finish this case: do not fill its rows from the recorded baseline.
            verdict = "incomplete"
        elif gid not in cg:
            if cand_case.get("status") in ("incomplete", "not-run"):
                verdict = "incomplete"
            else:
                row = removed_row
                verdict = "removed" if row else "regression"
        elif rv and rv.get("sha") and cv and cv.get("sha") and rv["sha"] != cv["sha"]:
            # The grader text differs from the one the baseline was recorded with: the expectation changed.
            row = changed_row
            verdict = "changed" if row else "regression"
            note = "grader differs from the one the baseline recorded"
        elif gid in bg and not complete(bc, bv):
            verdict = "incomplete"
        elif (complete(rc_, rv) and rv["passed"] == rv["of"] and gid in bg and bv["passed"] < bv["of"]):
            # The base no longer passes what its recorded baseline passed: the grader or its fixture changed
            # since the baseline was recorded (or the base became flaky). Either way it needs a reason.
            row = changed_row
            verdict = "changed" if row else "regression"
            note = "base fails an expectation its recorded baseline passed"
        elif recorded and gid not in rec and bv["passed"] < bv["of"]:
            # A grader added since the recorded baseline: the base is expected to fail it, so the
            # candidate must pass every run, as for an added case.
            if not complete(cc, cv):
                verdict = "incomplete"
            else:
                verdict = "added" if cv["passed"] == cv["of"] else "regression"
        elif bv["passed"] < bv["of"]:
            verdict = "unstable"
        elif not complete(cc, cv):
            verdict = "incomplete"
        elif cv["passed"] == cv["of"]:
            verdict = "same"
        else:
            row = changed_row
            verdict = "changed" if row else "regression"
        if verdict in ("regression", "incomplete"):
            bad += 1
        if row and verdict in ("changed", "removed"):
            note = f"changes.tsv ({row['version']}): {row['reason']}"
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
