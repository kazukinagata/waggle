#!/usr/bin/env python3
"""Structure check for the plugin eval cases (free; runs in CI on every PR).

For each plugin in common.EVAL_PLUGINS (or the roots given with --repo):
  - every invariants/<case>/graders/*.md parses and has a known grader type
  - every case has at least one positive grader showing the skill, or the plugin agent, under test ran
    (`type: tool_used`, `tool: Skill` or `Agent`, `min` >= 1)
  - every invariant has a fixture in some fixtures/vX.Y/, and every fixture has an invariant
  - every fixture's prompt.md names the case, and carries exactly one tag that is a skill or agent name
  - every fixture's `plugins:` paths resolve from <plugin>/eval-build/<case>/
  - every changes.tsv row has a known kind and points to an id that exists now or in a committed baseline
Exit 1 with one line per problem.
"""
import argparse
import glob
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common  # noqa: E402

GRADER_TYPES = {"tool_used", "regex", "llm", "script", "file_exists", "contains", "baseline"}
CHANGE_KINDS = {"changed", "removed"}


def skill_names(repo):
    names = set()
    for plugin in ["core"] + sorted(glob.glob(os.path.join(repo, "providers", "*"))):
        for d in glob.glob(os.path.join(repo, plugin, "skills", "*", "SKILL.md")):
            names.add(os.path.basename(os.path.dirname(d)))
    return names


def agent_names(repo):
    return {os.path.basename(p)[:-3] for p in glob.glob(os.path.join(repo, "core", "agents", "*.md"))}


def baseline_ids(repo):
    ids = set()
    for path in glob.glob(os.path.join(repo, "evals", "baselines", "*.json")):
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        for key, c in data.get("cases", {}).items():
            ids.add(key)
            for g in c.get("graders", {}):
                ids.add(f"{key}/{g}")
    return ids


def check(repo):
    problems = []
    skills, agents = skill_names(repo), agent_names(repo)
    known_ids = baseline_ids(repo)
    for plugin in common.EVAL_PLUGINS:
        evals = os.path.join(repo, plugin, "evals")
        cases = common.invariant_cases(evals)
        positives = {}
        if not cases:
            problems.append(f"{plugin}: no invariants/ cases")
        for case in cases:
            gdir = os.path.join(evals, "invariants", case, "graders")
            graders = sorted(glob.glob(os.path.join(gdir, "*.md")))
            if not graders:
                problems.append(f"{plugin}/{case}: no graders")
            positive = []
            for g in graders:
                gid = f"{plugin}/{case}/{os.path.basename(g)[:-3]}"
                known_ids.add(gid)
                try:
                    meta, _ = common.read_frontmatter(g)
                except ValueError as e:
                    problems.append(str(e))
                    continue
                if meta.get("type") not in GRADER_TYPES:
                    problems.append(f"{gid}: unknown grader type {meta.get('type')!r}")
                if meta.get("type") == "tool_used" and meta.get("tool") in ("Skill", "Agent") and int(meta.get("min", 0) or 0) >= 1:
                    positive.append(meta.get("input_match") or "")
            positives[case] = positive
            if graders and not positive:
                problems.append(f"{plugin}/{case}: no positive grader that the skill ran "
                                "(type: tool_used, tool: Skill or Agent, min >= 1)")
            known_ids.add(f"{plugin}/{case}")
            if not any(os.path.isfile(os.path.join(evals, "fixtures", v, case, "prompt.md"))
                       for v in common.fixture_versions(evals)):
                problems.append(f"{plugin}/{case}: invariant has no fixture in any fixtures/vX.Y/")

        for v in common.fixture_versions(evals):
            vdir = os.path.join(evals, "fixtures", v)
            for case in sorted(os.listdir(vdir)):
                cdir = os.path.join(vdir, case)
                if case == "mocks" or not os.path.isdir(cdir):
                    continue
                where = f"{plugin}/evals/fixtures/{v}/{case}"
                if case not in cases:
                    problems.append(f"{where}: fixture has no invariants/{case}/graders")
                prompt = os.path.join(cdir, "prompt.md")
                if not os.path.isfile(prompt):
                    problems.append(f"{where}: no prompt.md")
                    continue
                if os.path.isdir(os.path.join(cdir, "graders")):
                    problems.append(f"{where}: graders belong in invariants/{case}/graders, not in the fixture")
                try:
                    meta, _ = common.read_frontmatter(prompt)
                except ValueError as e:
                    problems.append(str(e))
                    continue
                if meta.get("name") != case:
                    problems.append(f"{where}: prompt.md name is {meta.get('name')!r}, expected {case!r}")
                tags = meta.get("tags") or []
                skill_tags = [t for t in tags if t in skills or t in agents]
                if len(skill_tags) != 1:
                    problems.append(f"{where}: needs exactly one tag naming the skill or agent under test, found {skill_tags}")
                elif positives.get(case) and not any(
                        p and re.search(p, json.dumps({"subagent_type" if skill_tags[0] in agents else "skill": name}))
                        for p in positives[case]
                        for name in (skill_tags[0], f"plugin:{skill_tags[0]}")):
                    problems.append(f"{where}: no positive grader's input_match matches the tagged skill or agent "
                                    f"{skill_tags[0]!r}")
                build_case_dir = os.path.join(repo, plugin, common.BUILD_DIR, case)
                for p in meta.get("plugins") or []:
                    target = os.path.normpath(os.path.join(build_case_dir, p))
                    if not os.path.isfile(os.path.join(target, ".claude-plugin", "plugin.json")):
                        problems.append(f"{where}: plugins entry {p!r} does not resolve to a plugin from "
                                        f"{plugin}/{common.BUILD_DIR}/{case}/")

        try:
            rows = common.read_changes(os.path.join(evals, "changes.tsv"))
        except ValueError as e:
            problems.append(str(e))
            rows = []
        for row in rows:
            if not re.fullmatch(r"\d+\.\d+\.\d+", row["version"]):
                problems.append(f"{plugin}/evals/changes.tsv:{row['line']}: version must be MAJOR.MINOR.PATCH, got {row['version']!r}")
            if row["kind"] not in CHANGE_KINDS:
                problems.append(f"{plugin}/evals/changes.tsv:{row['line']}: kind must be one of {sorted(CHANGE_KINDS)}")
            if f"{plugin}/{row['id']}" not in known_ids:
                problems.append(f"{plugin}/evals/changes.tsv:{row['line']}: {row['id']!r} is not a current or "
                                "baselined invariant id")
    return problems


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    args = ap.parse_args()
    problems = check(os.path.abspath(args.repo))
    for p in problems:
        print(p, file=sys.stderr)
    if problems:
        sys.exit(1)
    print("ok: eval cases are well-formed")


if __name__ == "__main__":
    main()
