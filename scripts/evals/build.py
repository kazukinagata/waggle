#!/usr/bin/env python3
"""Assemble a runnable eval directory from invariants (graders) and versioned fixtures.

  build.py --source <repo with the eval definitions> --target <tree whose skills are tested> --plugin core

The eval definitions always come from --source (the candidate checkout). --target may be another
commit's worktree: its plugin version picks, per case, the newest fixtures/vX.Y/<case> with X.Y <= that
version. The result goes to <target>/<plugin>/eval-build/<case>/ (same depth as evals/<case>/, so the
relative `plugins:` paths in prompt.md resolve unchanged) plus eval-build/build.json describing what
was picked. Cases with no fixture for the version are listed under "missing" and not built.
"""
import argparse
import json
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", required=True)
    ap.add_argument("--target", required=True)
    ap.add_argument("--plugin", required=True)
    args = ap.parse_args()

    evals = os.path.join(args.source, args.plugin, "evals")
    version = common.plugin_version(args.target, args.plugin)
    out = os.path.join(args.target, args.plugin, common.BUILD_DIR)
    if os.path.exists(out):
        shutil.rmtree(out)
    os.makedirs(out)

    mocks_v = common.pick_suite_mocks(evals, version)
    if mocks_v:
        shutil.copytree(os.path.join(evals, "fixtures", mocks_v, "mocks"), os.path.join(out, "mocks"))

    built, missing = {}, []
    for case in common.invariant_cases(evals):
        v = common.pick_fixture(evals, case, version)
        if v is None:
            missing.append(case)
            continue
        dst = os.path.join(out, case)
        shutil.copytree(os.path.join(evals, "fixtures", v, case), dst)
        shutil.copytree(os.path.join(evals, "invariants", case, "graders"), os.path.join(dst, "graders"))
        built[case] = v

    info = {"plugin": args.plugin, "plugin_version": version, "suite_mocks": mocks_v,
            "cases": built, "missing": missing}
    with open(os.path.join(out, "build.json"), "w", encoding="utf-8") as f:
        json.dump(info, f, indent=2)
        f.write("\n")
    print(json.dumps(info))


if __name__ == "__main__":
    main()
