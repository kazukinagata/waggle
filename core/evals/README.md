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

Every case also has a `skill-ran` (or equivalent) grader showing the skill under test was loaded.

## Layout and running

`invariants/<case>/graders/` holds what must stay true; `fixtures/v<major>.<minor>/<case>/` holds the prompt,
`case.yaml` and mocks for that version of the plugin. Run the cases with `scripts/run-evals.sh`, which
assembles both into `core/eval-build/` and passes the gated tools each case lists (e.g. `Bash`). See
[`evals/README.md`](../../evals/README.md) for the rules and the recorded baseline.
