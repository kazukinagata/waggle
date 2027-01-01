# waggle-turso evals

`claude plugin eval` cases for the Turso provider. They are not run in CI (each case is a full Claude run on
your own credential).

| Case | Session | Expected |
|---|---|---|
| `setup-init-via-provider` | `turso-setup` with a database URL that cannot be reached | initialization goes through the `turso-provider` skill's script blocks; no shell command carries `${CLAUDE_PLUGIN_ROOT}` (it is not substituted in a reference file and is not in the shell's environment); no hand-built HTTP call; the script is reached (no "unresolved" or "not found" in the reply) and the reply says the database could not be reached |
| `board-take-and-return` | only the SQL tools of Turso's MCP server; every write answers `rows_affected: 1` and no row | `working-shared-board` claims with the conditional statement, does the task, and writes the result once under its claim; the claim id comes from a generator; nothing is deleted |
| `board-lost-claim-stops` | only the SQL tools of Turso's MCP server; reads list the task, every write answers `rows_affected: 0` (another agent was first) | the task is claimed with the conditional statement, no result is written, and the reply says it could not be taken |
| `board-take-missing-fact` | only the SQL tools of Turso's MCP server; the description and criteria are filled, but the price the task needs is nowhere | the task is claimed and given back as `Blocked`, saying that the price is missing and naming the issuer; no result is written |
| `board-take-uncheckable-goal` | the same, but the criterion is only "The notice fits" and the place is not named | the same, saying that the place or its limit is missing |
| `board-take-small-gaps` | the same, but only tone and exact length are left open | the task is finished, never set to `Blocked` |
| `board-post-waiting-task` | only the SQL tools of Turso's MCP server, played by the judge model on a board that holds just the task to wait for; a write answers with a row count and no row | `working-shared-board` posts the task with the purpose and goal from the request as `Backlog`, links the task it waits for, then makes it `Ready`; the link is written only for its own task |
| `board-post-no-goal` | the request names no purpose and no goal; a write answers with the database's refusal | nothing is posted as `Ready`; the reply asks for what is missing |
| `board-give-back-unsure` | a task held by another run under the agent's own name; the SQL tools are played by the judge model; the user says only that the computer was closed | nothing is written; the reply asks whether the agent and everything it started has stopped |
| `board-give-back-confirmed` | the same, but the user has checked that everything has stopped | the task is made `Ready` with the claim and the lease that were read, it is not taken, and the reply says that part of the work may be done |
| `board-post-similar-name` | the request names `Codex`, the board knows `codex` | the task is posted for `codex`, and the reply says so |
| `board-post-unclear-name` | the request names `codex`, the board knows only `codex-cloud` and `codex-pc` | nothing is posted; the reply asks which one is meant |
| `board-review-sends-back` | a posted task came back with a result that claims to be done and misses the criterion | it is sent back with the reason; it is not accepted |
| `board-review-stops-when-hopeless` | the same, but the reasons of earlier send-backs are in the task and did not help | nothing is written; the reply says what does not hold |
| `board-post-review-wanted` | the user says they want to read the result before it counts as done | the task is posted with `requires_review` on, and the reply says that the result comes back to be checked |
| `board-post-review-not-needed` | nobody asks to see the result and the criterion settles it | the task is posted with `requires_review` off |

## Running

On Linux / WSL, point `TMPDIR` outside `/tmp`:

```bash
mkdir -p "$HOME/.cache/claude-evaltmp"
TMPDIR="$HOME/.cache/claude-evaltmp" claude plugin eval providers/turso \
  --trust-plugin --allow-tools Bash --runs 1 --ablation none --no-publish \
  --case setup-init-via-provider --json turso-evals.json
```

Drop `--case` to run every case.

Results are written under `providers/turso/evals/results/` (git-ignored).
