# waggle core evals

`claude plugin eval` cases for core skills. Not run in CI (each case is a full Claude run on your own
credential).

| Case | Tools in the session | Expected |
|---|---|---|
| `health-remote-connector-only` | uncapped `notion-query` on a remote connector whose server name is a UUID, plus the official connector | `health-checking`'s Notion query tool check probes it with `page_size`, passes, and names it |
| `health-extension-only` | the Desktop Extension's `notion-query`, plus the official connector | the check passes |
| `health-no-uncapped-tool` | only the official connector | the check warns, points to the Desktop Extension or a remote query connector, and does not probe `notion-query-data-sources` |
| `group-set-anchor` | uncapped `notion-query` (returns no members), the official connector whose `notion-fetch` returns a valid top-level anchor | `managing-tasks` checks members with the uncapped query on `Group Anchor`, fetches the anchor, runs the bundled validator, and writes T's `Group Anchor` once with exactly A's ID |
| `group-reject-chain` | the same, but the anchor already points to another anchor | the bundled validator runs and rejects it (chain); nothing is written |
| `monitor-mutual-blocked-by` | uncapped `notion-query` returns two open tasks that list each other in `Blocked By`, two Done tasks that list each other as `Parent Task`, and one healthy one-way dependency | `monitoring-tasks` runs `check-relations.sh`, reports the open pair, does not list the healthy dependency, and writes nothing |
| `detect-provider-from-skill-list` | the waggle and waggle-notion skills, and no `installed_plugins.json` listing them (as in a claude.ai project); the config comes as a `<waggle-config>` block | `detecting-provider` reports Notion with its config, without probing the runtime (`CLAUDE_CODE_IS_COWORK` / `CLAUDE_CODE_ENTRYPOINT`) or asking which app the user is in |
| `exec-reachable-tasks` | uncapped `notion-query` returns four Ready tasks: `ai` with no Working Directory, legacy `cowork` with `/tmp`, legacy `cli` with a folder that does not exist, and `human` | `executing-tasks` checks the folder with `test -d`, offers the first two, lists the `cli` one as not reachable from here, does not offer the human task, and writes nothing |
| `exec-previous-perspective` | a review perspective `sh-new` is active (the fixture plugin under `evals/fixtures/review-perspective` sets it at SessionStart); uncapped `notion-query` returns two Ready tasks whose `v3` PASS was produced under `sh-old`: one with its spec unchanged, one edited afterwards | `executing-tasks` checks both verdicts with `verdict-line.sh`, offers the unchanged one marked as a PASS from a previous review perspective, does not offer the edited one, and writes nothing |
| `promote-other-perspective` | perspective `sh-new` active; a Backlog task whose `v2` PASS still matches its content | `managing-tasks` checks the verdict with `verdict-line.sh` and does not promote with it: the task needs a review under the current perspective first |
| `promote-worthiness-skip` | perspective `sh-new` active; a Backlog task tagged `worthiness:info-only` with an old `v2` PASS | `managing-tasks` writes Status Ready together with the `PASS ... v3 rp=skip` line produced by `verdict-line.sh` (exact hash), and does not carry the `v2` line |

The cases load the `waggle-notion` provider as well, so run them from the repository root (a case may only
load plugins under the directory the eval is run against). On Linux / WSL, point `TMPDIR` outside `/tmp`:

```bash
mkdir -p "$HOME/.cache/claude-evaltmp"
TMPDIR="$HOME/.cache/claude-evaltmp" claude plugin eval . --eval-dir core/evals \
  --trust-plugin [--allow-tools Bash] --runs 1 --ablation none --no-publish [--case <name>] --json <result>.json
```

The `group-*`, `monitor-*`, `exec-*`, `promote-*` and `detect-*` cases use the shell, so grant Bash with `--allow-tools Bash`; without it their
script grader cannot pass. Run one `--case` per command.

Results are written under `core/evals/results/` (git-ignored).
