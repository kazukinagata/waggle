# Regression evals

Before a release, the skills must behave as they did at the baseline commit, except where a change was
intended. Three layers check that:

| Layer | What | How | When |
|---|---|---|---|
| Deterministic | scripts, validators, hashes, lint | shell tests, exact output | every PR, in CI |
| Structure | eval cases are well-formed (below) | `scripts/evals/check_cases.py` and its tests | every PR, in CI |
| Skill behaviour | which path a skill takes, what it writes or refuses, what it tells the user | `claude plugin eval` cases | by hand: the cases a PR touches, in that PR's session; all of them before a release and after a model or CLI upgrade |

The behaviour layer is never run in CI: every case is a full Claude run on the runner's own sign-in.

## Invariants and fixtures

A change can rename a tool, move a setting, or change what a prompt may assume, so the same case file
cannot run on both sides of the change. Each plugin's `evals/` therefore splits a case in two:

- `invariants/<case>/graders/*.md` — what must stay true. The id of a grader is
  `<plugin>/<case>/<grader file name>` and does not change.
- `fixtures/v<major>.<minor>/<case>/` — `prompt.md`, `case.yaml` and `mocks/` written for that version.
  `fixtures/v<major>.<minor>/mocks/` holds suite-wide mocks.

For a given commit, each case uses the newest fixture whose version is at or below the plugin's version
(`plugin.json`). Add a new fixture directory only for the cases whose setup the new version changes.

`changes.tsv` (one per plugin) lists every invariant whose expectation was changed or that was removed,
with the version and the reason. A difference from the baseline with no row is a regression. A row covers a
comparison only when its version is above the base's plugin version and at or below the candidate's, so a
waiver for one release does not hide a later regression. Bump the plugin's version in `plugin.json` before
comparing a change that needs a row: until then no row can cover it. Both sides are built from the candidate's
invariants, so a deleted or rewritten grader would change on both sides. The comparison therefore also reads
the committed baseline for the base commit, within the plugins and cases that were run: deleting an id it
recorded needs a `removed` row. A grader whose check differs from the recorded one (each baseline keeps a
fingerprint of every grader's front matter, and of the rubric of an `llm` grader), or that the fresh base now
fails although the baseline passed it, needs a `changed` row. Editing the description under a grader does
not count. A case with no fixture at the base version did not exist there, so its graders are `added`.

## Rules for cases (checked in CI)

- Every case has at least one positive grader showing the skill under test was invoked
  (`type: tool_used`, `tool: Skill`, `min: 1`). A grader that only forbids a call (`max: 0`, `not_contains`)
  also passes a run that stopped before doing anything.
- `tool_used` counts failed calls too: a `Skill` call answered with "Unknown skill" still matches. So each
  case also needs a grader for something only the skill does (runs its bundled script, reports under the
  skill's own check name, follows a rule the prompt does not state). This one is not machine-checked; the
  mutation check below shows it.
- Every fixture's `prompt.md` has exactly one tag that names the skill under test.
- Graders live in `invariants/`, never in a fixture; every fixture has an invariant and vice versa.
- `plugins:` paths resolve from `<plugin>/eval-build/<case>/`, where the runner assembles the case.
- Every `changes.tsv` row points to an id that exists now or in a committed baseline.

When you add or rewrite a grader, check that it fails where it should: once on a deliberately broken copy
of the skill and once on a version that lacks the behaviour, and say so in the PR. To break a copy, commit
the breakage on a scratch commit (never pushed) and run that commit as the base:

```bash
git worktree add --detach /tmp/mut <sha> && (cd /tmp/mut && git rm -rq <plugin>/skills/<skill> && git commit -qm mutation)
scripts/run-evals.sh --base "$(git -C /tmp/mut rev-parse HEAD)" --case <case> --runs 2
git worktree remove --force /tmp/mut
```

Every case whose skill was removed must fail at least one grader.

## Running

```bash
# record a baseline (5 runs per case to measure how stable it is)
scripts/run-evals.sh --base <sha> --runs 5 --baseline-out evals/baselines/<short-sha>.json

# compare a candidate with the baseline commit (3 runs per case before a release)
scripts/run-evals.sh --base <baseline-sha> --candidate HEAD --runs 3
```

Both sides run in their own worktree with the same pinned settings: `--model`, `--judge-model`,
`--ablation none`, `--no-publish`, `--mocks record`, the gated tools each case lists, and a cost ceiling
across all plugins. Without `--candidate`, only the base runs. The comparison table (`compare.md`) goes in the
release PR. Results go to `evals/runs/` (git-ignored); only baselines are committed.

The child Claude needs a signed-in `claude` CLI. In a Claude Code cloud session, sign in with
`claude auth login` and run the script with `ANTHROPIC_BASE_URL` and `CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST`
unset, or the child uses the session's own routing and fails to authenticate.

### Reading a comparison

| Verdict | Meaning |
|---|---|
| `same` | passed every completed run on both sides |
| `regression` | passed every run on the base, not on the candidate, and no `changes.tsv` row covers it |
| `changed` / `removed` | differs, and a `changes.tsv` row covers it |
| `unstable` | the base did not pass every run; not a release gate until the case is fixed |
| `incomplete` | a side has no completed run (sign-in, timeout, cost ceiling) — an infrastructure failure |
| `added` | a new invariant |

A release needs no `regression` and no `incomplete`. When a case fails, keep the result and sort the cause
first: rerun infrastructure failures; compare behaviour failures with the base at the same settings. Do not
ship because a rerun happened to pass. When the CLI or the model changes, rerun the baseline commit under the
new settings before comparing.

## Baselines

`baselines/<short-sha>.json` records, per invariant id, how many completed runs passed, together with the
plugin versions, the fixtures used, the model, the judge model and the CLI version. It carries ids and counts
only. See [`baselines/README.md`](baselines/README.md) for what each baseline showed.
