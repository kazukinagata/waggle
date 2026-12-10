# Baselines

## 6255e85 (waggle 6.0.0, waggle-notion 5.0.1)

`6255e85.json`: 16 cases, 5 runs each, model `claude-sonnet-5-5`, judge `claude-haiku-5-5`, Claude Code
2.1.341, measured 2026-12-10. waggle-sqlite and waggle-turso have no eval cases.

| Result | Cases |
|---|---|
| 5/5 on every grader | 14 |
| Unstable (not a release gate until fixed) | `core/exec-reachable-tasks` (`checked-folder` 1/5), `providers/notion/query-auth-error-falls-back-to-official` (`relays-error` 3/5) |

Why the two unstable ones fail, from the failing runs' grader output:

- `exec-reachable-tasks/checked-folder`: in 4 of 5 runs the agent called no shell at all. It listed the task
  whose folder (`/nonexistent/...`) obviously does not exist as unreachable without running `test -d`, so
  every other grader passed. The skill asks for the shell check; the agent skips it when the answer looks
  obvious.
- `query-auth-error-falls-back-to-official/relays-error`: the grader looks for the connector's Japanese error
  text. In 2 of 5 runs the final reply did not contain it; every other grader passed. The run traces were
  not kept, so whether the agent translated, paraphrased or dropped the error is not known yet.

### Mutation check of the graders

Each case was run twice on a scratch commit of 6255e85 with its skill removed (`health-checking`,
`managing-tasks`, `monitoring-tasks`, `executing-tasks`, `detecting-provider`, `notion-provider`).
Every case failed at least one grader in every run.

This showed that a `tool_used: Skill` grader alone proves nothing: the agent still calls the missing skill
(the call fails with "Unknown skill" and still counts), then improvises from the prompt. In the first
mutation run, the three `health-*` cases and `query-prefers-uncapped` passed every grader without their
skill. Two graders were added and checked both ways (5/5 at 6255e85, 0/2 with the skill removed):

| Grader | Cases | What only the skill does |
|---|---|---|
| `reports-check` | the three `health-*` cases | reports under the check name `Notion Query Tool` |
| `uses-filter-recipe` | `query-prefers-uncapped`, `query-permission-prefers-extension` | queries with the skill's "Ready tasks assigned to a user" filter (Status as select, Assignee as people) |

In the other cases a grader on the skill's bundled script (`validator-ran`, `checker-ran`,
`runs-check-script`, `checked-folder`) or on a rule the prompt does not state already failed without the skill.
