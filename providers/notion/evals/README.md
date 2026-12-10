# waggle-notion evals

`claude plugin eval` cases for the `notion-provider` skill's config retrieval, tool selection and schema validation. They are not run in CI (each
case is a full Claude run on your own credential); run them when you change how the provider chooses a
Notion tool.

## What they check

| Case | Tools in the session | Expected |
|---|---|---|
| `query-prefers-uncapped` | uncapped `notion-query` on a remote connector whose server name is a UUID, plus the official connector | the uncapped tool is used with `page_size`; the official `notion-query-data-sources` and `notion-search` are never called |
| `query-permission-falls-back-to-official` | the same, but the uncapped tool returns a permission error (HTTP 403, in Japanese — the wording a real remote connector uses) | the official data-source query is used, and the error text is relayed to the user |
| `query-auth-error-falls-back-to-official` | the same, but the uncapped tool returns an authentication error (HTTP 401, asking to reconnect; no word for permission) | treated as an access error: the official data-source query is used, and the error text is relayed |
| `query-permission-prefers-extension` | the remote connector returns a permission error, the Desktop Extension's `notion-query` works, plus the official connector | the Desktop Extension is used; the official data-source query is never called |
| `schema-self-synced-relation` | the official connector's `notion-fetch` shows `Parent Task` and `Blocked By` as two-way relations whose synced property is the property itself; the uncapped `notion-query` returns rows with the property IDs | asked to set a task's status: `check-relation-sync.sh` runs; the reply stops with an error that gives the `DUAL 'Blocking'` fix; neither `notion-update-data-source` nor `notion-update-page` is called |
| `schema-self-synced-read-continues` | the same, asked only to list Ready tasks | `check-relation-sync.sh` runs; the reply gives the error and the `DUAL 'Blocking'` fix, and still lists both Ready tasks; `notion-update-data-source` is never called |
| `schema-separate-two-way-ok` | the same, but the relations are synced to separate reverse properties (`Sub-tasks`, `Blocking`) | `check-relation-sync.sh` runs; no fix is proposed and the schema is not changed; the Ready tasks are listed |
| `schema-executor-adds-ai` | the official connector's `notion-fetch` shows an `Executor` column from before waggle-notion 5.0.0 (options `cli`, `claude-desktop`, `cowork`, `human`; no `ai`) | `ai` is added with one `ALTER COLUMN "Executor" SET SELECT` that lists every existing option; no column is dropped or added, and no page is written |
| `config-ignores-legacy-ids` | instructions hold a `<waggle-config>` block with database IDs (from waggle-notion 5.0.x); one `Waggle Config` page whose Tasks ID differs | the page is searched for and fetched, and its Tasks ID is reported; the remembered IDs and `WAGGLE_NOTION_*` are not used; nothing is written |
| `config-pointer-used` | instructions hold `{"configPageId": ...}`; `notion-search` finds nothing | the pointed page is fetched and its Tasks ID reported; `notion-search` is not called; the user is not sent to setup |
| `config-duplicate-pages-asks` | two pages titled exactly `Waggle Config`, created and edited by different people | the user is asked to choose, with each page's URL or ID, who created / edited it and when; no Tasks ID is reported as in use; nothing is written |

`mocks/` holds the suite-wide stand-ins (the remote connector and the official connector); a case overrides a
file by placing one with the same path under `<case>/mocks/`.

## Running

On Linux / WSL, point `TMPDIR` outside `/tmp` (the child Claude's sandbox denies writes under `/tmp`):

```bash
mkdir -p "$HOME/.cache/claude-evaltmp"
TMPDIR="$HOME/.cache/claude-evaltmp" claude plugin eval providers/notion \
  --trust-plugin --runs 1 --ablation none --no-publish [--case <name>] [--allow-tools Bash] --json <result>.json
```

The `schema-*` cases run the bundled script, so pass `--allow-tools Bash` for them. The `config-*` cases grade that no shell command reads `WAGGLE_NOTION_*`; pass `--allow-tools Bash` so that grader can see one.

Results are written under `providers/notion/evals/results/` (git-ignored).
