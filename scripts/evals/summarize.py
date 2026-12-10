#!/usr/bin/env python3
"""Fold `claude plugin eval --json` results into one summary keyed by invariant id.

  summarize.py --ref <sha> --meta <run-meta.json> --out <summary.json> <plugin>=<result-dir> ...

Each <result-dir> holds one <case>.json per case (as run-evals.sh writes them) and the build.json the
fixtures came from. Grader ids are <plugin>/<case>/<grader>. A run that ended with an error (auth,
timeout, crash) is counted as incomplete, not as a pass or a failure of any grader.
The summary carries only ids and counts, never grader configs, so it holds no tool names.
"""
import argparse
import glob
import json
import os


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ref", required=True)
    ap.add_argument("--meta", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--incomplete", action="store_true", help="the runner already knows this side is incomplete")
    ap.add_argument("dirs", nargs="+")
    args = ap.parse_args()

    with open(args.meta, encoding="utf-8") as f:
        meta = json.load(f)
    summary = {"schema": 1, "ref": args.ref, **meta, "plugins": {}, "cases": {}, "incomplete": bool(args.incomplete)}

    for spec in args.dirs:
        plugin, d = spec.split("=", 1)
        with open(os.path.join(d, "build.json"), encoding="utf-8") as f:
            build = json.load(f)
        summary["plugins"][plugin] = {"version": build["plugin_version"], "suite_mocks": build["suite_mocks"],
                                      "fixtures": build["cases"], "missing_fixture": build["missing"]}
        for case in build["missing"]:  # no fixture for this version: reported, never run
            summary["cases"][f"{plugin}/{case}"] = {"status": "no-fixture"}
        sel_path = os.path.join(d, "selected.txt")
        selected = None
        if os.path.isfile(sel_path):
            with open(sel_path, encoding="utf-8") as f:
                selected = {line.strip() for line in f if line.strip()}
        for case in build["cases"]:
            if selected is not None and case not in selected:
                continue
            key = f"{plugin}/{case}"
            path = os.path.join(d, f"{case}.json")
            if not os.path.isfile(path):
                summary["cases"][key] = {"status": "not-run"}
                summary["incomplete"] = True
                continue
            with open(path, encoding="utf-8") as f:
                res = json.load(f)
            summary.setdefault("claude_version", res.get("claudeVersion"))
            cases = [c for c in res.get("cases", []) if c["name"] == case]
            if not cases:
                summary["cases"][key] = {"status": "not-run"}
                summary["incomplete"] = True
                continue
            c = cases[0]
            runs = c["arms"].get("with", [])
            ok = [r for r in runs if not r.get("error")]
            errors = sorted({str(r["error"])[:160] for r in runs if r.get("error")})
            shas = build.get("grader_sha", {}).get(case, {})
            graders = {g["name"]: {"passed": 0, "of": len(ok), **({"sha": shas[g["name"]]} if g["name"] in shas else {})}
                       for g in c["graders"]}
            for r in ok:
                for g in r.get("graders", []):
                    if g.get("scored", True) and g["name"] in graders and g.get("passed"):
                        graders[g["name"]]["passed"] += 1
            expected = meta.get("runs_per_case") or len(runs)
            want = set(build.get("grader_sha", {}).get(case, {})) or set(graders)
            all_graders = all({g["name"] for g in r.get("graders", [])} >= want for r in ok) and set(graders) >= want
            entry = {
                "status": ("complete" if runs and len(runs) == expected and len(ok) == len(runs) and all_graders
                           and not res.get("partial") else "incomplete"),
                "runs": len(runs),
                "completed": len(ok),
                "passed_runs": sum(1 for r in ok if r.get("passed")),
                "graders": graders,
            }
            if errors:
                entry["errors"] = errors
            if res.get("partial"):
                entry["partial_reason"] = res.get("partialReason")
            if entry["status"] != "complete":
                summary["incomplete"] = True
            summary["cases"][key] = entry

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2, sort_keys=False)
        f.write("\n")


if __name__ == "__main__":
    main()
