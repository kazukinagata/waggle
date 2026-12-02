---
name: notion-provider
description: Notion-specific provider implementation for waggle. Loaded when the active provider is notion.
user-invocable: false
---

# Waggle — Notion Provider

This file contains all Notion-specific implementation details for waggle.
Load this file when the active provider is **notion**.

**Silent operation:** This skill runs as an internal step of an invoking skill. Return
results to the invoking flow without user-facing narration — the caller owns all user
communication. Only errors, warnings, and prompts required to proceed may surface directly.

## Config Retrieval

When `detecting-provider` requests config retrieval for the Notion provider, follow these steps to populate `headless_config`:

### Step 1: Cache fast path (environment-aware)

Check the cache for resolved DB IDs before searching Notion. The cache mechanism differs by `execution_environment`:

- **`cli` / `claude-desktop`**: read env vars from the running shell. The full set of cached IDs is:

  | env var | `headless_config` field | required |
  |---|---|---|
  | `WAGGLE_NOTION_TASKS_DB_ID` | `tasksDatabaseId` | yes |
  | `WAGGLE_NOTION_TEAMS_DB_ID` | `teamsDatabaseId` | optional |
  | `WAGGLE_NOTION_INTAKE_LOG_DB_ID` | `intakeLogDatabaseId` | optional |
  | `WAGGLE_NOTION_SPRINTS_DB_ID` | `sprintsDatabaseId` | optional |
  | `WAGGLE_NOTION_ACTIVE_THREADS_DB_ID` | `activeThreadsDatabaseId` | optional |

  Read every env var that is set and copy it into the corresponding `headless_config` field.

- **`cowork`**: scan the active system prompt / available context for a block of the form:
  ```
  <waggle-config>
  {
    "tasksDatabaseId": "...",
    "teamsDatabaseId": "...",
    "intakeLogDatabaseId": "...",
    "sprintsDatabaseId": "...",
    "activeThreadsDatabaseId": "..."
  }
  </waggle-config>
  ```
  If present and parseable as JSON, copy each key into the corresponding `headless_config` field (same mapping as the table above; keys not present in the JSON remain unset). The Cowork JSON shape is the source of truth — a user who pastes only `tasksDatabaseId` and `teamsDatabaseId` gets a fast path with `intakeLogDatabaseId` etc. left unset, identical to the CLI / Desktop case where only those env vars are exported.

If the cache provides at least `tasksDatabaseId`, populate `headless_config` and skip to Schema Validation. Otherwise continue to Step 2. (Optional IDs missing from the cache do **not** force a fallback — Step 2 only runs when `tasksDatabaseId` itself is absent. Downstream skills that need an unset optional ID must fetch the Config page on demand at that point.)

### Step 2: Resolve via "Waggle Config" page (cache miss path)

Call `notion-search` with query `"Waggle Config"`. The MCP tool performs a partial-match / semantic search, so apply this **client-side filter** to the results before doing anything else:

```
keep only results where:
  result.title == "Waggle Config"   (exact, case-sensitive)
  AND result.type == "page"
  AND result is not trashed/archived
```

Discard everything else. In particular, member-scoped databases such as `Waggle:Hori`, `Waggle:Funase`, parent pages like `メンバー別：Waggle`, or any other partial-match hit MUST be dropped — they are never the Config page.

After filtering:

- **0 results**: no Config page exists. Instruct the user to run the `setting-up-tasks` skill, then stop. (There is no legacy fallback — the `Agentic Tasks Config` legacy name was removed in 2.6.0.)
- **1 result**: this is the Config page. Proceed.
- **2+ results**: a workspace has multiple `Waggle Config` pages. Ask the user which one to adopt.

`notion-fetch` the chosen page ID, parse the JSON code block, and populate `headless_config` with:

- `tasksDatabaseId` (required)
- `teamsDatabaseId` (optional)
- `sprintsDatabaseId` (optional — exists after setting-up-scrum)
- `intakeLogDatabaseId` (optional — exists after first ingesting-messages run)
- `activeThreadsDatabaseId` (optional — exists after first ingesting-messages run that registers a thread)

### Step 3: Cache populate (after Step 2 succeeds)

Persist the resolved IDs so the next session hits the fast path instead of running search again. Behavior differs by `execution_environment`:

- **`cli` / `claude-desktop`**: auto-write to `~/.claude/settings.json`.
  - Read the existing file (create with `{}` if missing), preserve all other keys, and merge each resolved ID into the `env` field using the table from Step 1:
    - `WAGGLE_NOTION_TASKS_DB_ID` ← `tasksDatabaseId`
    - `WAGGLE_NOTION_TEAMS_DB_ID` ← `teamsDatabaseId` (only if present in `headless_config`)
    - `WAGGLE_NOTION_INTAKE_LOG_DB_ID` ← `intakeLogDatabaseId` (only if present)
    - `WAGGLE_NOTION_SPRINTS_DB_ID` ← `sprintsDatabaseId` (only if present)
    - `WAGGLE_NOTION_ACTIVE_THREADS_DB_ID` ← `activeThreadsDatabaseId` (only if present)
  - If a key is already set to the resolved value, no-op. If the existing value differs, overwrite (the searched-and-fetched value is authoritative — the previous cache was stale).
  - This is silent (no user prompt) — env-var caching is non-intrusive.

- **`cowork`**: ask the user **at most once per session** whether to cache:
  > "Would you like to cache these Notion DB IDs in your Cowork Global Instructions so future sessions skip the Notion search? Paste the block below into Global Instructions if Yes."
  >
  > Options: `Yes — show paste block` / `Later`
  >
  > If `Yes`: display
  > ```
  > <waggle-config>
  > { ...JSON with all resolved IDs... }
  > </waggle-config>
  > ```
  > If `Later`: set a session-local flag `cowork_cache_prompt_dismissed = true` and do not ask again this session. The next session will ask again until the user pastes the block (and the block is found in Step 1).

### Recovery from stale cache

If Step 1 returns a cached `tasksDatabaseId` but Schema Validation (next section) fails with a `404` "Could not find database with ID" error from Notion, treat the cache as stale: discard all cached IDs in `headless_config`, fall through to Step 2 (search), and re-populate the cache via Step 3 with the freshly-resolved IDs.

**Precedence over the Error Handling table**: this recovery path takes precedence over the `Database access denied → Terminal` row in the Error Handling table at the bottom of this file. Do **not** halt the current step when the failure originates from a Step 1 cached value — the same 404 signal is non-terminal in that specific context because the search-based fallback may resolve a fresh ID. The Error Handling table's terminal classification continues to apply for every other origin (e.g. a query against a task ID, a relation update, a Schema Validation failure during normal Step 2 operation).

**Second failure is terminal**: if Schema Validation **still** fails with the same 404 after Step 2 resolves a fresh ID — meaning the Config page itself contains a stale ID (e.g. the Tasks DB was deleted in Notion but the Config page was not updated) — treat it as terminal at that point. Surface the error verbatim, and instruct the user either to update the Config page's `tasksDatabaseId` to point at the current Tasks DB, or to re-run `setting-up-tasks` to recreate the DB and rewrite the Config page.

> **Note:** `maxConcurrentAgents` may exist in legacy config files but is no longer used. Ignore it if present.

## Schema Validation

After loading config, verify Core fields by calling `notion-fetch` with `tasksDatabaseId` and inspecting the returned schema's `properties` object.

Required Core fields (16): `Title`, `Description`, `Acceptance Criteria`, `Status`, `Blocked By`, `Priority`, `Executor`, `Requires Review`, `Execution Plan`, `Working Directory`, `Session Reference`, `Dispatched At`, `Agent Output`, `Error Message`, `Issuer`, `Quality Verdict` (added in v2.8.0 for the quality gate cache; see waggle-protocol § Quality Spec).

### Auto-Repair (Missing Fields)

If any Core field is missing, automatically repair using `notion-update-data-source`.
First obtain the data source ID via `notion-fetch` on the database URL.
Then run the appropriate DDL (one `ADD COLUMN` per call):

| Missing Field | Repair DDL |
|---|---|
| Status | `ADD COLUMN "Status" SELECT('Backlog':gray, 'Ready':blue, 'In Progress':yellow, 'In Review':orange, 'Done':green, 'Blocked':red, 'Cancelled':purple)` |
| Priority | `ADD COLUMN "Priority" SELECT('Urgent':red, 'High':orange, 'Medium':yellow, 'Low':blue)` |
| Executor | `ADD COLUMN "Executor" SELECT('cli':purple, 'claude-desktop':green, 'cowork':blue, 'human':gray)` |
| Dispatched At / Due Date | `ADD COLUMN "<field>" DATE` |
| Issuer | `ADD COLUMN "Issuer" CREATED_BY` (v2.8.1+; was `PERSON` in earlier versions. See "Migration Guide: v2.7.x → v2.8.1" below if upgrading an existing DB.) |
| Quality Verdict | `ADD COLUMN "Quality Verdict" RICH_TEXT` |
| Blocked By | `ADD COLUMN "Blocked By" RELATION('<TASKS_DS_ID>', DUAL 'Blocking' 'blocking')` (its own call — never batch it with another relation; `<TASKS_DS_ID>` is the Tasks data source ID) |
| (other text fields) | `ADD COLUMN "<field>" RICH_TEXT` |

After repair, re-verify and continue. **Never ask the user to manually add a missing field.** (A relation synced to itself is the one schema problem waggle does not repair on its own; see "Relation Direction Check" below.)

The `Quality Verdict` column stores the Reviewer verdict cache. It is populated automatically by the `reviewing-quality` skill — users do not edit it directly. Format: `<verdict> hash=<8hex> @<iso8601> v2` (legacy `v1` lines still exist on tasks promoted before core 4.0.0 and remain dispatchable; some carry a retired `suppressed-until` trailing key, ignored by parsers). See the `reviewing-quality` skill for the authoritative cache format.

### Relation Direction Check (Parent Task, Blocked By)

waggle reads `Parent Task` and `Blocked By` as one-way pointers: a child points at its parent, a blocked
task points at its blockers. Notion can show the reverse direction in one of two ways:

- **Two-way with a separate reverse property** (`Sub-tasks`, `Blocking`): correct. Since waggle-notion
  3.11.0, setup creates the relations this way. waggle never reads or writes the reverse property.
- **Two-way synced to itself** (the same property on both pages): broken. Linking A to B also writes B to
  A, so every pair points both ways. Both tasks of a blocking pair look blocked and are never dispatched,
  and a parent looks like its own child's child.
- **Two-way synced to another field waggle reads** (for example `Parent Task` ⇄ `Blocked By`): broken.
  Setting a parent also writes the child into the parent's blockers.

`notion-fetch` cannot tell these apart on its own: it shows the synced property only as
`propertyUrl: collectionProperty://<data source>/<base64 of the synced property's ID>` and never shows a
property's own ID. A row from a Notion API query does (`properties.<name>.id`).

Run the check when `Parent Task` or `Blocked By` in the fetched schema has a `propertyUrl`. If neither has
one, they are one-way and there is nothing to check.

1. Query one row of the Tasks DB through the query paths in "Querying Tasks": the bash script with the
   limit argument (`query-tasks.sh <tasksDatabaseId> "" "" 1`, which sends `page_size: 1` and does not
   paginate), or the uncapped `notion-query` with `page_size: 1`. The official connector's data-source
   query does not return property IDs: with only that path, the result is `unknown` for every two-way
   field, so skip the script and continue as for `ok: true` (a failure already confirmed earlier in the
   session still applies).
2. Run the block below, replacing the `JSON` heredoc body with `{"state": <the JSON inside
   <data-source-state> of the fetch result, verbatim — the whole object, not its schema>, "row": <the
   first page object of the query result, verbatim, or null>}`:

```bash
IN="$(mktemp)" || { echo "waggle: no temporary file; relation direction not checked." >&2; exit 1; }
cat >"$IN" <<'JSON'
{"state": {...}, "row": {...}}
JSON
SCRIPT=scripts/check-relation-sync.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
  case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
    if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
      [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
  esac
fi
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" "$IN"
```

The output is `{ok, fields: [{name, state, reverse, message}]}`, with `state` one of `one_way`, `two_way`,
`self_synced`, `cross_synced` (synced to another field waggle reads; `reverse` names it), `unknown`.

- `ok: true`: continue. For an `unknown` field, continue without a message; the `monitoring-tasks` skill
  reports pairs that point both ways.
- `ok: false`: report an error. Name each `self_synced` or `cross_synced` field, say that waggle's
  dependency and hierarchy checks are wrong while it stays that way, and give the fix (one call per named
  field). Then:
  - For an operation that only reads and reports (`monitoring-tasks`, viewing or listing tasks, a health
    check), put the error first and continue: the report is how a person finds the affected pairs.
  - For anything else (creating or updating a task, status transitions, choosing or dispatching the next
    task), **stop**: do not carry on with the operation, and do not show the row fetched for the check as a
    result.
  - Keep the result for the rest of the session. Later operations in the same session may skip schema
    validation, so every later write, status transition or dispatch on this database stops the same way
    until the user says the fix was applied and the check, run again, reports each field that failed as
    `two_way` or `one_way`. A rerun that reports such a field as `unknown` does not clear the block.
  - This holds at the provider's write boundary: before any create or update of a task page through this
    provider, whichever skill asks for it, apply the session's result (and run the check first if it has
    not run in this session).

  The fix:

  ```
  ALTER COLUMN "Parent Task" SET RELATION('<TASKS_DS_ID>', DUAL 'Sub-tasks' 'subtasks')
  ALTER COLUMN "Blocked By" SET RELATION('<TASKS_DS_ID>', DUAL 'Blocking' 'blocking')
  ```

  The change keeps the property and its links. It does not remove the reverse links already written: every
  existing pair still points both ways and needs a person to decide which direction is the real one and
  remove the other. Do **not** run the fix automatically — it changes how the workspace sees the
  database, and the cleanup needs a person. An `ALTER` to a one-way relation has no effect on a
  self-synced relation; use the `DUAL` form above.
- If the script exits non-zero with an input error, rebuild the input from the tool results (the whole
  `<data-source-state>` object as `state`) and run it once more.
- If the block reports the skill directory unresolved, or the script still fails, the relation direction
  was not checked. Do not compare the IDs in the model. Treat it like `ok: false` without a fix to give:
  a read-only report continues with a warning that the direction was not checked; a write, status
  transition or dispatch stops and says why.

## Migration Guide: v2.7.x → v2.8.1 (Issuer column type change)

In v2.8.1 the Issuer column type changes from `PERSON` (a writable people property) to `CREATED_BY` (a read-only built-in property auto-populated by Notion with the API token's owning user). Auto-repair handles fresh databases automatically, but a database already initialized under v2.7.x has the old `PERSON`-typed column and the auto-repair check will see Issuer as present-but-wrong-type. It will NOT replace the column on its own — the change is destructive (existing Issuer values are lost) and so the user must run it manually.

### Why this change

Under the old design, every skill flow had to set `Issuer = current_user` explicitly. Empirically ~27% of tasks ended up with empty Issuer because the flows had multiple ways to drop the field — third-party automations posting directly to Notion, intake flows omitting Issuer in the payload, scheduled tasks where `current_user` could not be resolved. Switching to `created_by` lets Notion enforce auto-population at the data store level, eliminating all of those paths in one step.

### Trade-offs to acknowledge before migrating

- **Existing Issuer values are lost.** Notion does not support converting a `PERSON` column to `CREATED_BY` in place. The migration drops the old column and adds a fresh `CREATED_BY` column. Notion then back-fills the new column on every existing row using each row's stored `created_by` metadata — so Issuer will be 100% populated immediately after migration, but the values reflect the **actual creator** of each page, not any deliberate "issuer override" that may have been written into the old column.
- **Single-issuer model.** `CREATED_BY` returns one user, not an array. If your prior workflow relied on multi-issuer tasks, that capability is gone.
- **No more proxy/override.** If a teammate previously created tasks "on behalf of" someone else by writing the other person's user into Issuer, that override is lost; the actual creator's identity surfaces instead. The recommended replacement is to set `Assignee` to the intended owner and leave Issuer alone.

### Migration procedure

**Do these steps in order.** Skipping step 2 or running step 3 before step 2 will permanently destroy all existing Issuer values with no in-DB recovery path (only your step-1 backup file can restore them).

1. **Back up the current Issuer values.** Query the Tasks DB via the Notion API and dump `(page_id, page_url, title, properties.Issuer)` to a local JSON file. Keep this file outside the repo (or git-ignore it) — it contains user IDs from your workspace and serves as an audit trail of overrides that the new column type cannot represent.

2. **Add a `CREATED_BY`-typed verification column** while the old `PERSON`-typed `Issuer` column is still present. This must happen *before* step 3 — adding the verification column gives Notion an opportunity to back-fill it from each page's `created_by` metadata so you can confirm the new column type produces the expected values before dropping the old one.

   ```
   ADD COLUMN "Created By (verification)" CREATED_BY
   ```

   After this DDL, re-query a sample of pages and confirm that `Created By (verification)` is populated for every existing row. If it is not (for example, if your Notion workspace has rows created by deleted users), STOP here and decide whether to proceed — those rows will end up with empty Issuer after step 3.

3. **Drop the old `Issuer` column and rename the verification column into place.** Run as a single DDL transaction:

   ```
   DROP COLUMN "Issuer"; RENAME COLUMN "Created By (verification)" TO "Issuer"
   ```

   Doing this in two transactions (step 2 then step 3) rather than one big transaction avoids a window where the canonical `Issuer` name does not exist.

   If Notion appends `" 1"` to the renamed column (it does this when an internal trash entry for the original name still exists), run a second rename: `RENAME COLUMN "Issuer 1" TO "Issuer"`.

4. **Verify.** Re-query the database and confirm:
   - The `Issuer` property has `"type": "created_by"` in the schema.
   - All existing pages return a non-empty Issuer value (Notion back-fills from each page's `created_by` metadata).
   - The fill rate is 100%.

5. **Update your config.** No config changes are needed — `headless_config` does not reference Issuer's type.

If you need to revert, restore from your backup JSON manually (no rollback script is shipped).

## MCP Tool Reference

- `notion-create-pages` — Create a task (parent: `{ "data_source_id": TASKS_DS_ID }`)
- `notion-update-page` — Update task properties
- `notion-fetch` — Get a database, data source, or single task by URL/ID
- `notion-search` — Full-text/semantic search across pages by name (e.g. finding the Waggle Config page during bootstrap). NOT for filtered task queries — server-side property filters such as Assignee/Status are unsupported. Use the Querying Tasks flow instead.
- `notion-get-comments` / `notion-create-comment` — Read/write task comments

## Updating Relation Fields

Relation fields (Blocked By, Parent Task, Group Anchor, Sprint) hold arrays of page IDs. Group Anchor and Parent Task hold at most one ID: always write them with `replace` (or clear), never `append`. Use the appropriate path below.

### Relation Update Path Detection

The available path depends on `execution_environment` because `NOTION_TOKEN` is exposed to the shell only in CLI; in Claude Desktop / Cowork the token is injected directly into MCP tool invocations and cannot drive a bash script.

**CLI (`execution_environment = "cli"`):**
1. `NOTION_TOKEN` env var available in shell (check: `[ -n "$NOTION_TOKEN" ] && echo "SET" || echo "NOT SET"`) → Path 1 (bash script)
2. Otherwise → Path 3 (official connector), if available
3. Otherwise → warn the user

**Claude Desktop / Cowork (`execution_environment = "claude-desktop"` or `"cowork"`):**
1. A tool that writes a relation property with `replace` / `append` modes is available (the Desktop
   Extension's `notion-update-relation`) → Path 2
2. Otherwise, the official Notion connector's page update (`notion-update-page`) is available → Path 3
3. Otherwise → warn the user

If no path is available, warn the user. The warning depends on environment:

- **CLI**: "Relation field updates require `NOTION_TOKEN` to be available in your shell environment, or the official Notion connector. Set `NOTION_TOKEN` in `~/.claude/settings.json` env block, or export it in your shell profile."
- **Claude Desktop / Cowork**: "Relation field updates need the Notion Desktop Extension or the official Notion connector. Install or connect one of them via the plugin setup."

### Path 1: Bash Script (CLI, requires NOTION_TOKEN)

```bash
SCRIPT=scripts/update-relations.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
  case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
    if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
      [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
  esac
fi
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  <page_id> <property_name> <mode> [page_id_1] [page_id_2] ...
```

The leading eight lines resolve the skill directory for the runtime the shell is
actually running in; the `provider-contract` skill defines the canonical resolver and
explains why each clause is required. Resolution and invocation must stay in the same
Bash call. If the block reports the directory unresolved, warn the user that the
relation update did not happen and stop — do not hand-roll a Notion API call in its
place.

- **mode `replace`**: Set the relation to exactly the provided IDs (zero IDs = clear)
- **mode `append`**: Merge with existing values (dedup)

#### Examples

Same block; only the arguments change.

| Purpose | Arguments |
|---|---|
| Set Blocked By to multiple tasks | `"<page_id>" "Blocked By" replace "<blocker_id_1>" "<blocker_id_2>"` |
| Append a blocker | `"<page_id>" "Blocked By" append "<new_blocker_id>"` |
| Set Parent Task (single value) | `"<page_id>" "Parent Task" replace "<parent_id>"` |
| Set Group Anchor (single value) | `"<page_id>" "Group Anchor" replace "<anchor_id>"` |
| Clear Group Anchor | `"<page_id>" "Group Anchor" replace` |
| Clear a relation | `"<page_id>" "Blocked By" replace` |

### Path 2: Desktop Extension (relation-writing tool, Claude Desktop / Cowork)

Call the Desktop Extension's `notion-update-relation` tool with:
- `page_id`: the Notion page UUID
- `property_name`: relation property name (e.g., `"Blocked By"`, `"Parent Task"`)
- `mode`: `"replace"` or `"append"`
- `relation_ids`: array of page IDs (omit or `[]` with replace to clear)

Returns a minimal confirmation echo: `{ok, page_id, property_name, mode, relation_ids}` where `relation_ids` is the post-update final state (the merged + deduplicated list for `append`). If you need other page fields after the update, re-fetch the page.

### Path 3: Official Notion Connector (`notion-update-page`)

The official connector's `notion-update-page` accepts a relation property as an array of page IDs (or page
URLs) in `update_properties`. It always **replaces** the whole relation, so:

- **replace**: write exactly the target IDs.
- **append**: fetch the page with `notion-fetch`, read the relation's current IDs, and write the existing IDs
  plus the new ones (deduplicated). Never write only the new IDs — that drops the existing relations.
- **clear**: write an empty array.

### When to use

Use the relation update path for **any** relation field update. For non-relation fields, continue using `notion-update-page`. On Paths 1 and 2, a single task update that changes both relation and non-relation fields requires two calls.

## Setting the Attachments Property

`Attachments` is a `files`-type property (waggle `file[]`). Local files are uploaded via the Notion File
Upload API and Notion hosts them; external URLs are stored as-is. The Notion `files` array is **overwritten**
on each write, so `append` is a read-modify-write (fetch existing entries, merge, write back).

### Attachments Path Detection

Same environment split as relation updates — `NOTION_TOKEN` is exposed to the shell only in CLI; in
Claude Desktop / Cowork the token is injected into MCP tool invocations and cannot drive a bash script.

**CLI (`execution_environment = "cli"`):** `NOTION_TOKEN` available in shell → Path 1 (bash script);
otherwise Path 3 (official connector) if available; otherwise warn the user.

**Claude Desktop / Cowork:**
1. A tool that sets a files property with `replace` / `append` modes is available (the Desktop Extension's
   `notion-set-files-property`, v1.2.0+) → Path 2
2. Otherwise, the official Notion connector's page update (`notion-update-page`) is available → Path 3.
   Uploading a **local file** on that path additionally needs `notion-create-file-upload` and a shell;
   external URLs and clearing the property need neither.
3. Otherwise → warn that the operation needs the Notion Desktop Extension v1.2.0+ or the official Notion
   connector (with a shell, for local files).

### Path 1: Bash Script (CLI, requires NOTION_TOKEN)

```bash
SCRIPT=scripts/attach-file.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
  case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
    if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
      [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
  esac
fi
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  <page_id> <property_name> <mode> [--file <path>]... [--url <name> <url>]...
```

- **mode `replace`**: set the property to exactly the provided files (zero files = clear)
- **mode `append`**: merge with existing entries
- `--file <path>`: local file, uploaded via the File Upload API (repeatable)
- `--url <name> <url>`: external file entry, stored as-is (repeatable; `name` is required by Notion)

Prints `{ok, page_id, property, files: [...]}` on success.

### Path 2: Desktop Extension (files-property tool, Claude Desktop / Cowork)

Call the Desktop Extension's `notion-set-files-property` tool with:
- `page_id`: the Notion page UUID
- `property_name`: the files property name (e.g. `"Attachments"`)
- `mode`: `"replace"` or `"append"`
- `files`: array of `{ file_path }` (local upload) and/or `{ name, url }` (external) entries

Returns `{ok, page_id, property_name, mode, files}` where `files` is the post-update final state.

### Path 3: Official Notion Connector (upload, then `notion-update-page`)

Uploading a local file needs a shell that can reach the network (Claude Code, Claude Desktop, Cowork). In an
environment without a shell (e.g. claude.ai), local files cannot be uploaded; public URLs can still be
attached, and the property can still be cleared (write an empty list).

1. For each local file, call `notion-create-file-upload`. Send the file's bytes from the shell as a
   multipart form-data POST to the upload URL it returns, as that tool's result instructs. Keep the file
   upload ID.
2. Call `notion-update-page` with `update_properties` setting the files property to the list of entries:
   file upload IDs for local files, and URLs for external entries.

**`append` when the task already has attachments — confirm first.** The official connector returns existing
entries only as URLs, without their display names. Writing them back together with the new entry resets every
existing entry's display name to its stored file name (or, for an external link, to the name derived from the
URL); the files and links themselves are kept. So before appending to a non-empty files property:
- if the Desktop Extension's `notion-set-files-property` is available, use Path 2 instead (it keeps names);
- otherwise tell the user that the existing attachments' display names will be reset, and append only if they
  agree. Attaching to a task with no attachments yet, or `replace`, has no such loss.

### Caveats

- **Upload requires the integration's "Insert content" capability** (same as page-body image upload); a
  `403 restricted_resource` means it is missing.
- Uploaded entries are stored as `type:"file"` and Notion serves them through a short-lived signed URL.
  The Desktop Extension (v1.3.0+) **does not return that URL**: a hosted entry comes back with `url: null`
  from both its write and read tools, because possession of the URL is authorization for as long as it
  lives. The official connector does show it; treat it as a credential and never paste it outside this
  conversation. External entries return their stable `external.url`, which is not a secret. To read a hosted
  attachment's contents, see "Reading the Attachments Property".
- Local-file uploads are capped at 20MB (Notion single-part upload).

## Reading the Attachments Property

Setting `Attachments` has been possible since v2.13.0; **reading** it was not, so an executor holding only
the task could see that a file was attached but never what it said. Use the first available path:

1. **Desktop Extension** — its `notion-read-files-property` tool (v1.3.0+) with the page ID and the property
   name. It never shows you the signed URL (see below).
2. **Official Notion connector, with a shell** — `notion-fetch` the page; the files property comes back as a
   list of URLs. A Notion-hosted entry's URL is signed and expires within minutes, so download each one
   **immediately** from the shell into a private temporary directory and read the saved file. External
   entries are plain URLs; fetch them with a general-purpose tool if needed. **The signed URL is a
   credential while it lives: never paste it outside this conversation** (not into Slack, Notion, a task
   field, a commit, or any record).
3. Otherwise — re-fetch the task and warn the user that attachment contents are unavailable rather than
   guessing at them. There is no CLI script counterpart yet.

Two things to know before relying on the Desktop Extension tool:

- **External entries are not fetched.** A `type:"external"` entry means Notion stores only a URL; the bytes
  were never there. The tool returns the name and URL, and you fetch it with a general-purpose tool if you
  need to. Notion-hosted entries are the ones the tool actually retrieves.
- **The signed URL is never returned.** A hosted entry comes back with `url: null` — that is the credential
  being withheld, not a missing value. Do not try to reconstruct or log it. Text-bearing files come back
  inline; everything else is written to a local path the tool reports.

**A tool is not a substitute for a readable spec.** The protocol requires a task to be self-contained: an
executor holding only the task's fields must be able to tell what is required without opening an attachment.
This tool makes an attachment reachable; it does not make requirements that live inside one reviewable, and
the quality reviewer judges the spec, not the attachment. Inline text-bearing attachments into the page body
and summarize what a binary one establishes — then use this tool for detail.

## Page Body Images

Two operations on images in a task page **body** (blocks, not database properties): **upload** (append an image block — e.g. an agent attaching a screenshot to a task) and **read** (make images pasted in the body visible to the agent — e.g. a mockup a human pasted as task context).

### Image Path Detection

The available path depends on `execution_environment` because `NOTION_TOKEN` is exposed to the shell only in CLI; in Claude Desktop / Cowork the token is injected directly into MCP tool invocations and cannot drive a bash script.

**CLI (`execution_environment = "cli"`):**
1. `NOTION_TOKEN` env var available in shell (check: `[ -n "$NOTION_TOKEN" ] && echo "SET" || echo "NOT SET"`) → Path 1 (bash scripts)
2. Otherwise → warn the user (no fallback)

**Claude Desktop / Cowork (`execution_environment = "claude-desktop"` or `"cowork"`):**
1. Tools that upload an image to a page body and read a page's body images are available (the Desktop
   Extension's `notion-upload-image` / `notion-read-images`, v1.1.0+) → Path 2
2. Otherwise, the official Notion connector is available and you can run shell commands → Path 3
3. Otherwise → warn the user

In CLI without `NOTION_TOKEN`, Path 3 applies too if the official connector is available.

If no path is available, warn the user. The warning depends on environment:

- **CLI**: "Page-body image operations require `NOTION_TOKEN` to be available in your shell environment, or the official Notion connector. Set `NOTION_TOKEN` in `~/.claude/settings.json` env block, or export it in your shell profile."
- **Claude Desktop / Cowork**: "Page-body image operations need the Notion Desktop Extension v1.1.0 or later, or the official Notion connector with a shell. Install or connect one of them via the plugin setup." (The extension's image tools were added in v1.1.0 — their absence on an otherwise-working install means an older extension version.)

### Path 1: Bash Scripts (CLI, requires NOTION_TOKEN)

**Upload** — append an image to a page body from a local file or an external URL:

```bash
SCRIPT=scripts/upload-image.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
  case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
    if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
      [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
  esac
fi
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Operation not performed." >&2; exit 1; }
# from a local file:
bash "$SKILL_DIR/$SCRIPT" <page_id> </path/to/image.png> ["caption"]
# or from an external URL:
bash "$SKILL_DIR/$SCRIPT" <page_id> --url <https://example.com/image.png> ["caption"]
```

Prints `{ok, page_id, block_id, image_type}` on success.

**Download** — save all page-body images to local files:

```bash
SCRIPT=scripts/download-images.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
  case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
    if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
      [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
  esac
fi
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" <page_id> [output_dir]
```

Prints a JSON manifest `{images: [{block_id, path, mime_type, source_type, caption}]}` (default `output_dir`: `${TMPDIR:-/tmp}/notion-images/<page_id>`). View the images by reading the saved files with the Read tool.

### Path 2: Desktop Extension (Claude Desktop / Cowork, extension v1.1.0+)

**Upload** — call the Desktop Extension's `notion-upload-image` tool with:
- `page_id`: the Notion page UUID
- exactly one of `file_path` (local image file, max 20MB) or `external_url` (public image URL)
- `caption`: optional caption text

Returns `{ok, page_id, block_id, image_type}`.

**Read** — call the Desktop Extension's `notion-read-images` tool with:
- `page_id`: the Notion page UUID
- `max_images`: optional cap on inline images (default 10)
- `block_ids`: optional filter to specific image blocks
- `include_nested`: recurse into toggles/columns/callouts (default true, depth 3)

The result is a text part with a JSON summary (`{count, total_found, images, skipped}`; `images[i].index` maps to the i-th image part) followed by the images as inline image content — they are directly visible, no file handling needed.

### Path 3: Official Notion Connector (with a shell)

**Upload** — call `notion-create-file-upload`, send the image's bytes from the shell as a multipart
form-data POST to the upload URL it returns (as that tool's result instructs), then call
`notion-update-page` with `insert_content` to add an image block that references the file upload.

**Read** — `notion-fetch` the page. Images in the body appear as `notion-file-block://` references; pass
them to `notion-get-file-download-urls`, download each URL **immediately** from the shell into a private
temporary directory (the URLs are signed and expire within minutes), and view the saved files with the Read
tool. Never paste those URLs outside this conversation.

### Caveats

- **Upload requires the integration's "Insert content" capability.** A `403 restricted_resource` on upload means the capability is missing — enable it at https://www.notion.so/profile/integrations (integration → Capabilities → Insert content), then retry. Read paths work without it.
- Local-file uploads are capped at 20MB (Notion single-part upload); Notion free workspaces enforce a lower per-file cap and return their own error.
- `file`-type image URLs returned by the Notion API are signed and expire after ~1 hour (the official connector's download URLs within minutes). Paths 1 and 2 download immediately, so callers never handle raw URLs; on Path 3 download at once yourself. Do not cache or re-share URLs from raw block fetches.
- Paths 1 and 2 skip images over 5MB (the model cannot view larger images): the extension tool reports them in `skipped`, the bash script warns on stderr. The extension tool additionally skips non-raster types (svg, tiff, heic) and reports requested `block_ids` that match no image — all in `skipped` with a reason.

## Delete Operation

Notion does not support hard delete via the API. To delete a task, archive the page:

```
notion-update-page page_id="<page_id>" archived=true
```

This removes the page from views but retains it in Notion's trash (recoverable for 30 days).

## Schema: Notion Property -> Canonical Role

### Core Fields (15 required — verify existence at session start)

| Property | Notion Type | Canonical Role | Notes |
|---|---|---|---|
| Title | title | `task_title` | Task name |
| Description | rich_text | `task_description` | Orchestrator-written detail |
| Acceptance Criteria | rich_text | `task_acceptance_criteria` | Verifiable completion conditions |
| Status | select | `task_status` | Backlog / Ready / In Progress / In Review / Done / Blocked / Cancelled |
| Blocked By | relation | `task_blocked_by` | Self-relation (dependency). Empty or all blockers Done = actionable. One-way, or two-way with the separate reverse `Blocking`; never synced to itself |
| Priority | select | `task_priority` | Urgent / High / Medium / Low |
| Executor | select | `task_executor` | cli / claude-desktop / cowork / human |
| Requires Review | checkbox | `task_requires_review` | On -> must pass In Review. Off -> can go directly to Done |
| Execution Plan | rich_text | `task_execution_plan` | Orchestrator's plan written before dispatch. write-once |
| Working Directory | rich_text | `task_working_directory` | Absolute path to the working directory |
| Session Reference | rich_text | `task_session_ref` | Written after dispatch: tmux session name / Scheduled task ID |
| Dispatched At | date | `task_dispatched_at` | Dispatch timestamp. Used for timeout detection |
| Agent Output | rich_text | `task_agent_output` | Execution result |
| Error Message | rich_text | `task_error_message` | Written on failure only. Query with "Error Message is not empty" |
| Issuer | created_by | `task_issuer` | Who created/initiated this task. **Auto-populated by Notion on insert; read-only.** Do NOT pass Issuer in `notion-create-pages` properties — Notion will reject the write. v2.8.1+ (was `people` in v2.7.x). |

### Extended Fields (optional — graceful degradation if absent)

| Property | Notion Type | Canonical Role | Notes |
|---|---|---|---|
| Context | rich_text | `task_context` | Background info, constraints |
| Artifacts | rich_text | `task_artifacts` | PR URLs, file paths (newline-separated) |
| Repository | url | `task_repository` | GitHub repository URL |
| Start Date | date | `task_start_date` | ISO format |
| Due Date | date | `task_due_date` | ISO format |
| Tags | multi_select | `task_tags` | Free tags |
| Parent Task | relation | `task_parent` | Self-relation (hierarchy). One-way, or two-way with the separate reverse `Sub-tasks` (display only; waggle never reads or writes it); never synced to itself. Created by setup (`notion-setup`) |
| Group Anchor | relation | `task_group_anchor` | One-way self-relation to the anchor of the task's group (at most one). v3.10.0+. Constraints: the `provider-contract` skill (Grouping Field) |
| Assignee | people | `task_assignee` | Human executor assignment |
| Attachments | files | `task_attachments` | Files attached as task data. Notion hosts uploads via the File Upload API (`supportsFileHosting=true`). Set and read per "Setting the Attachments Property" / "Reading the Attachments Property" (bash script, Desktop Extension, or the official connector). v2.13.0+ |
| Branch | rich_text | `task_branch` | Git branch name (e.g. feature/task-slug). Leave blank to work on the current branch |
| Source Message ID | rich_text | `task_source_message_id` | Messaging tool message unique ID (e.g. Slack `channel_id:ts`). Used for cross-member dedup |
| Acknowledged At | date | `task_acknowledged_at` | Auto-set when assignee sees the task. Reset on delegation. |
| Created At | created_time | `task_created_at` | Auto-populated by Notion on page creation. Read-only. |

### Auto-Repair DDL for Extended Fields

If `Start Date` is missing and needed, repair with:
```
ADD COLUMN "Start Date" DATE
```

If `Source Message ID` is missing and needed, repair with:
```
ADD COLUMN "Source Message ID" RICH_TEXT
```

If `Acknowledged At` is missing and needed, repair with:
```
ADD COLUMN "Acknowledged At" DATE
```

If `Created At` is missing, repair with:
```
ADD COLUMN "Created At" CREATED_TIME
```

If `Group Anchor` is missing and needed, repair with (its own call — never batch it with another relation):
```
ADD COLUMN "Group Anchor" RELATION('<TASKS_DS_ID>')
```
`<TASKS_DS_ID>` is the Tasks data source ID (the `collection://` ID from `notion-fetch` on the Tasks database).
This creates a one-way relation (unlike `Blocked By` and `Parent Task`, which setup creates two-way with a separate reverse property; see "Relation Direction Check"). "Needed" means a skill is about to write
Group Anchor: the caller checks the property exists before that write and calls this repair if not. If the DDL is
rejected, tell the user to add a one-way relation property named `Group Anchor` to the Tasks database itself,
then skip the Group Anchor write (graceful degradation). After the column exists, the workspace owner can limit
it to one page in the property's settings in the Notion UI.

If `Attachments` is missing and needed, repair with:
```
ADD COLUMN "Attachments" FILES
```
Being an Extended field, this is best-effort: if the DDL is rejected, instruct the user to add a
"Files & media" property named `Attachments` manually, and continue with graceful degradation (an absent
property reads back as no attachments). The `FILES` type maps to a Notion "Files & media" property.

## Intake Log Database

The Intake Log DB tracks processed message IDs to avoid reprocessing. It is created automatically by the ingesting-messages skill on first run.

| Property | Notion Type | Required | Description |
|---|---|---|---|
| Message ID | title | Yes | Message unique ID (e.g. Slack: `channel_id:ts`) |
| Tool Name | select | Yes | Options: `slack` / `teams` / `discord` |
| Processed At | date | Yes | Processing timestamp (ISO 8601) |

The database ID is stored in the config page as `intakeLogDatabaseId`.

## Querying Tasks

Use the first available query path. The detection depends on `execution_environment` because server-side filtering is delivered by different mechanisms in each environment — bash script (CLI) vs. an MCP query tool (Claude Desktop / Cowork).

### The Two Families of Notion Query Tools

A session can expose two unrelated families of tools that both query a Notion database. Choose by this
criterion, not by which one is listed first:

- **The uncapped query tool** — queries a database with Notion API `filter` / `sorts` and pages through
  results with `page_size` / `start_cursor` / `filter_properties`. It has no workspace-wide quota. It is
  provided either by the Notion Desktop Extension or by a remote MCP connector your organization runs.
  Recognize it by its unqualified name being exactly `notion-query` and by those parameters. The server
  part of the full tool name differs per environment (a connector name chosen by the organization, or an
  opaque id such as a UUID in Cowork), so never assume a particular prefix.
- **The official Notion connector's data-source query** (unqualified name `notion-query-data-sources`) —
  shares one query quota across the whole workspace on some Notion plans. When the quota is exhausted the
  query fails for everyone.

**Rule: use the uncapped query tool first. Use the official data-source query only when no uncapped query
tool is available, or when every uncapped query tool returned an access error (see "Access errors" under
Path 2).** Match the uncapped tool
by the exact unqualified name `notion-query` — not by prefix and not by "a tool with `notion` and `query`
in its name", which would select `notion-query-data-sources`.

### Query Path Detection

**CLI (`execution_environment = "cli"`):**
1. `NOTION_TOKEN` env var available in shell (check: `[ -n "$NOTION_TOKEN" ] && echo "SET" || echo "NOT SET"`) → Path 1 (bash script)
2. Otherwise → Path 2 or Path 3 below, in that order, if available
3. Otherwise → halt the current step and surface the error to the user. See "Error Handling for Query Path" below.

**Claude Desktop / Cowork (`execution_environment = "claude-desktop"` or `"cowork"`):**
In these environments `NOTION_TOKEN` is not exposed to the shell, so the bash script is not usable.
1. An uncapped query tool is available → Path 2
2. Otherwise, the official connector's data-source query is available → Path 3
3. Otherwise → halt the current step and surface the error to the user. See "Error Handling for Query Path" below.

### Path 1: Notion API Bash Script (CLI, requires NOTION_TOKEN)

Call the query script for server-side filtering:

```bash
SCRIPT=scripts/query-tasks.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
  case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
    if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
      [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
  esac
fi
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "<tasksDatabaseId>" '<filter_json>' '<sort_json>'
```

The leading eight lines resolve the skill directory for the runtime the shell is
actually running in; see the `provider-contract` skill for why each clause is required.
Resolution and invocation must stay in the same Bash call. If the block reports the
directory unresolved, halt per "Error Handling for Query Path" below — do not fall back
to `notion-search` and do not improvise an API call.

The script returns `{"results": [...]}` with full page objects including all properties. It follows every
cursor; an optional fourth argument `<limit>` (1–100) sends that `page_size` and returns only the first page
(pass `""` for filter and sort to skip them).

#### Filter Recipes

**Tasks assigned to a user:**
```json
{"property":"Assignee","people":{"contains":"<user_id>"}}
```

**Ready tasks assigned to a user:**
```json
{"and":[{"property":"Status","select":{"equals":"Ready"}},{"property":"Assignee","people":{"contains":"<user_id>"}}]}
```

**In Progress tasks (for concurrency check):**
```json
{"and":[{"property":"Status","select":{"equals":"In Progress"}},{"property":"Assignee","people":{"contains":"<user_id>"}}]}
```

**Ready tasks by executor and assignee (single executor):**
```json
{"and":[{"property":"Status","select":{"equals":"Ready"}},{"property":"Executor","select":{"equals":"cowork"}},{"property":"Assignee","people":{"contains":"<user_id>"}}]}
```

**Ready tasks by executor and assignee (multiple executors — for cli/claude-desktop environments):**
```json
{"and":[{"property":"Status","select":{"equals":"Ready"}},{"or":[{"property":"Executor","select":{"equals":"cli"}},{"property":"Executor","select":{"equals":"claude-desktop"}},{"property":"Executor","select":{"equals":"cowork"}}]},{"property":"Assignee","people":{"contains":"<user_id>"}}]}
```

**Sort by Priority then Due Date:**
```json
[{"property":"Priority","direction":"ascending"},{"property":"Due Date","direction":"ascending"}]
```

**Blocked tasks owned by user (via Assignee OR Issuer fallback):**
```json
{"and":[{"property":"Status","select":{"equals":"Blocked"}},{"or":[{"property":"Assignee","people":{"contains":"<user_id>"}},{"and":[{"property":"Issuer","created_by":{"contains":"<user_id>"}},{"property":"Assignee","people":{"is_empty":true}}]}]}]}
```

**Ready human tasks owned by user (via Assignee OR Issuer fallback):**
```json
{"and":[{"property":"Status","select":{"equals":"Ready"}},{"property":"Executor","select":{"equals":"human"}},{"or":[{"property":"Assignee","people":{"contains":"<user_id>"}},{"and":[{"property":"Issuer","created_by":{"contains":"<user_id>"}},{"property":"Assignee","people":{"is_empty":true}}]}]}]}
```

> **v2.8.1 note**: the Issuer filter syntax shifted from `"people":{...}` to `"created_by":{...}` to match the new column type. The operator names (`contains`, `is_empty`) are the same.

#### Hierarchy Queries

**Subtasks of a parent task:**
```json
{"property":"Parent Task","relation":{"contains":"<parent_task_id>"}}
```

**Check if a task is a parent (has children):** Query with the subtasks filter above. If results are non-empty, the task has children.

**Check if a candidate parent is itself a subtask:** Fetch the candidate parent with `notion-fetch` and check if its `Parent Task` relation is empty. If non-empty, it is already a subtask and cannot be used as a parent (2-level limit).

#### Group Queries

**Group members (tasks whose anchor is the given task):**
```json
{"property":"Group Anchor","relation":{"contains":"<anchor_task_id>"}}
```

Read every page (`has_more`) before concluding there are no members. Verified on a production Tasks database
with the uncapped query tool on 2026-12-02, using the same filter on `Parent Task`. A non-existent ID returns
an empty list, not an error, so fetch the anchor first to tell "no members" from "no such task".

**Group members must come from Path 1 or Path 2.** Path 3 cannot be relied on to filter by a relation's
contents. When only Path 3 is usable, report the group lookup as unverifiable (`hasMembers: "unknown"` for
validating-fields) instead of reading an empty or partial result as "no members".

**A candidate anchor's own shape:** `notion-fetch` the candidate and read its `Group Anchor` (all IDs),
`Parent Task` and `Status`. An archived page counts as missing.

### Path 2: Uncapped Query Tool (Desktop Extension or remote connector)

Uses the same filter recipes as Path 1 above. Call the uncapped query tool with:
- `database_id`: the `tasksDatabaseId`
- `filter`: filter JSON
- `sorts`: sort JSON
- `page_size` (1-100): **always pass it.** The tool then returns one Notion API page at a time, and the
  response includes `has_more` and `next_cursor` so the caller can iterate. Without it, the Desktop
  Extension aggregates every page server-side (risking the MCP host's token cap on large databases), while
  a remote connector returns only its first default-sized page — so omitting it either overflows or
  silently truncates.
- `start_cursor` (optional): pass the previous response's `next_cursor` to fetch the next page.
- `filter_properties` (optional, array of Notion property IDs): when set, only the named properties appear
  in each result's `properties` object. Reduces payload but does not strip Notion's page-level metadata.

Returns `{"results": [...], "has_more": <boolean>, "next_cursor": <string or null>}` in the same Notion API
format as Path 1. Iterate while `has_more` is true.

**The tool must honor `page_size`.** A Desktop Extension older than v0.4.0 exposes the same tool name but
silently ignores `page_size` and `start_cursor` and always returns the aggregated full result set —
defeating the pagination strategy and risking the original token-cap overflow. A connector built without
pagination would behave the same. **How to detect at runtime**: when calling with `page_size`, check whether
the response contains a `has_more` field. If it does not, the tool is ignoring `page_size`; halt the calling
step and surface "The Notion query tool in use ignores `page_size` (a Notion Desktop Extension older than
v0.4.0, or a connector without pagination). Update the Desktop Extension, or use a query connector that
paginates, to run paginated queries on this database." Users can also check this proactively via the
`health-checking` skill, which probes for it.

**Access errors.** A remote connector can decline a user while still listing its tool. The decline comes back
as the tool's error result, worded by whoever runs the connector and often in the user's language, so judge
it by meaning, not by an exact phrase. Treat any of these as an access error:
- an HTTP 403, or a message that the user lacks the permission (or grant, or role) to use the tool, or is
  not allowed to use it;
- an HTTP 401, or a message that the user's login could not be verified, or that the user should reconnect
  or sign in again.

Not access errors: "database not found" (handle per "Error Handling for Query Path" below), a rejected
filter, or "busy, retry later" — switching tools does not help with those.

When the uncapped query tool returns an access error:
1. If another uncapped query tool is available (e.g. the Desktop Extension alongside a remote connector),
   retry the same call with it.
2. Otherwise, use Path 3.
3. Either way, tell the user the error text verbatim, so they can ask whoever runs that connector for access
   (or reconnect it).

### Path 3: Official Connector's Data-Source Query (fallback only)

Use only per the rule in "The Two Families of Notion Query Tools". Call `notion-query-data-sources` against
the data source of the **database the caller asked about** — the Tasks data source for task queries, but the
Intake Log's, Active Threads', or an external database's own data source when the caller targets one (fetch
that database with `notion-fetch` to find its data source if you do not have it). Translate the needed filter
recipe into that tool's query form, and follow its own pagination.

**Its rows are not Notion page objects.** They carry property values by property name, not the
`properties.<Name>.<type>` structure that Paths 1 and 2 return. Before handing results on — to
"Post-Processing", "Displaying Task Lists", or a caller that reads Notion page objects — map each row to the
fields that consumer needs (page ID, title, status, priority, …) by property name. When a consumer needs
the full page object (e.g. a relation's IDs, or a field the row did not carry), `notion-fetch` that page. Tell the user once per run that the query used the official connector because no uncapped
query tool was usable. If it fails because the shared quota is exhausted, halt per "Error Handling for Query
Path" below — do not retry in a loop and do not fall back to `notion-search`.

### Error Handling for Query Path

- If no query path is available, OR a structured query call returns a database-access error like `Could not find database with ID: <id>. Make sure the relevant pages and databases are shared with your integration <name>`, do NOT fall back to `notion-search`.
- Halt the current step (not the whole skill). Surface the Notion API error verbatim. The caller (e.g. `running-daily-tasks`) prompts the user `[Continue to next step] [End]` after surfacing the error.

Halt-message templates per environment:

- **CLI, `NOTION_TOKEN` missing and no query tool usable**: "Cannot run Notion database query: NOTION_TOKEN is not exposed to the shell. Set it in `~/.claude/settings.json` env block, then re-run. Step halted."
- **Claude Desktop / Cowork, no query tool usable**: "Cannot run Notion database query: no Notion query tool is available in this session. Install the Notion Desktop Extension, or connect a Notion query connector (remote MCP) or the official Notion connector, then re-run. Step halted."
- **Official connector's shared quota exhausted (Path 3)**: surface the error verbatim, then add: "The official Notion connector's query quota is exhausted for now. Install the Notion Desktop Extension or connect a Notion query connector to query without that quota, or retry later. Step halted."
- **Any environment, Notion API returned `Could not find database with ID …`**: surface the API error verbatim, then add: "The integration `<integration name from error>` does not have access to this database. In Notion, share the database with the integration. If you also use `ingesting-messages`, share the Intake Log and Active Threads databases with the same integration. Then re-run. Step halted."

The `notion-search` fallback was removed in 2.5.6 because it cannot filter on people properties server-side and returned tasks owned by other assignees, while masking the real setup error.

### Post-Processing (all paths)

- **Blocked By resolved**: Check that the `Blocked By` relation array is empty OR fetch each referenced task's Status and confirm all are "Done". This cannot be filtered server-side.
- **Sort** (if not done server-side): Priority — Urgent > High > Medium > Low; then by Due Date (earliest first).

### Displaying Task Lists

When displaying queried tasks to the user in list or table format, reduce each result to display-relevant fields to prevent output truncation. Apply this jq shape to the `results` array returned by Path 1 or Path 2 (for Path 3, produce the same fields from each row by property name, as described there):

```jq
[.results[] | {
  id: .id,
  title: (.properties.Title.title[0].plain_text // ""),
  status: (.properties.Status.select.name // ""),
  priority: (.properties.Priority.select.name // ""),
  executor: (.properties.Executor.select.name // ""),
  assignee: ([.properties.Assignee.people[]?.name] | join(", ")),
  start_date: (.properties["Start Date"].date.start // ""),
  due_date: (.properties["Due Date"].date.start // ""),
  blocked_by: (([.properties["Blocked By"].relation[]?.id] | length | tostring) + " deps")
}]
```

For single-task detail views (update, status change), use the full page object.

### Fetch All Tasks

To retrieve all tasks (e.g. for view server data push), use the detected query path with no filter:

- **Path 1 (CLI)**: the query-script block from "Path 1" above with `"<tasksDatabaseId>"`
  as the only argument (no filter/sort args). Keep the resolver lines — they are part of
  the invocation, not an optional preamble.
- **Path 2**: call the uncapped query tool with `database_id: <tasksDatabaseId>`, no `filter` / `sorts`,
  and `page_size: 100`; iterate with `next_cursor` while `has_more` is true.
- **Path 3**: only per the rule in "The Two Families of Notion Query Tools".
- If no path is available: halt per "Error Handling for Query Path" above.

No post-processing needed (no Blocked By filter, no sort required).

## Querying Any Notion Database

When querying ANY Notion database (not just the Tasks DB — e.g., Intake Log, external databases), use the same per-environment detection as the Tasks DB query:

**CLI:**
1. `NOTION_TOKEN` env var available → call the bash script, resolving the skill
   directory in the same Bash call:

   ```bash
   SCRIPT=scripts/query-tasks.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
   if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
     case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
       if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
         [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
     esac
   fi
   [ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Operation not performed." >&2; exit 1; }
   bash "$SKILL_DIR/$SCRIPT" "<database_id>" '<filter_json>' '<sort_json>'
   ```
2. Otherwise → the Claude Desktop / Cowork order below.

**Claude Desktop / Cowork:**
1. An uncapped query tool is available → call it with the target database ID and filter, always passing
   `page_size` (1-100) and iterating with the response's `has_more` / `next_cursor`. See Path 2 above for
   full parameter docs and for what to do on an access error (HTTP 401 or 403, or a decline of this user).
2. Otherwise → the official connector's data-source query, per Path 3 above.
3. Otherwise → halt and surface the error per "Error Handling for Query Path" above. Do not fall back to notion-search.

## Task Record Reference

When referring to a task in dispatch prompts and completion instructions, use:
- **Task ID**: the Notion page ID (from the `id` field when the task was created)
- **Update instruction**: "Use `notion-update-page` with page ID `<Page ID>` to write results to Agent Output and update Status."

In the Claude Desktop environment, the dispatch prompt is set as the Scheduled Task's prompt.
Notion MCP tools (notion-update-page) are available in both environments.

## On Completion Template

The following template is injected into dispatch prompts by `executing-tasks`. Placeholders are resolved at dispatch time.

```
Notion page ID for this task: <task_id>

On completion, perform the following:
1. Use notion-update-page with page ID <task_id> to write execution results to the "Agent Output" field
2. Update Status:
   - If Requires Review = ON: "In Review"
   - If Requires Review = OFF: "Done"
3. On error: write error details to "Error Message" and update Status to "Blocked"
4. If the Notion update fails, ignore the error and complete execution
```

## Pushing Data to View Server

After any task operation (create, update, delete), push fresh data to the local view server:

1. Use **Fetch All Tasks** (above) to retrieve all tasks from the tasks database
2. Format the response as a `TasksResponse` JSON object:
   ```json
   { "tasks": [...], "updatedAt": "<ISO timestamp>" }
   ```
3. POST to `http://localhost:3456/api/data` with `Content-Type: application/json`

```bash
# Silently skip if server is not running
curl -s http://localhost:3456/api/health -o /dev/null 2>/dev/null && \
  curl -s -X POST http://localhost:3456/api/data \
    -H "Content-Type: application/json" -d '<json>' -o /dev/null 2>/dev/null || true
```

### View Server Field Mapping

| Notion Property | TasksResponse Field |
|---|---|
| `id` (page ID) | `id` |
| Title | `title` |
| Description | `description` |
| Acceptance Criteria | `acceptanceCriteria` |
| Status | `status` |
| Blocked By | `blockedBy` (array of page IDs) |
| Priority | `priority` |
| Executor | `executor` |
| Requires Review | `requiresReview` |
| Execution Plan | `executionPlan` |
| Working Directory | `workingDirectory` |
| Session Reference | `sessionReference` |
| Dispatched At | `dispatchedAt` |
| Agent Output | `agentOutput` |
| Error Message | `errorMessage` |
| Context | `context` |
| Artifacts | `artifacts` |
| Repository | `repository` |
| Start Date | `startDate` |
| Due Date | `dueDate` |
| Tags | `tags` |
| Parent Task | `parentTaskId` |
| Group Anchor | `groupAnchorId` (first ID or null; when the relation holds more than one ID, monitoring reports it) |
| Assignee | `assignee` |
| Attachments | `attachments` (normalize each `files[]` entry to `{url, name}`: `url` from `file.url`/`external.url`, `name` from the entry name. Provider-hosted URLs may already be expired in a pushed snapshot.) |
| Issuer | `issuer` |
| Acknowledged At | `acknowledgedAt` |
| Created At | `createdAt` |
| `url` (page URL) | `url` |
| Sprint (relation) | `sprintId` / `sprintName` |
| (not in Notion) | `complexityScore`, `backlogOrder` |

---

## Identity: Resolve Current User

Called by `resolving-identity` shared skill when `active_provider = notion`.

1. Call `notion-get-users` with `user_id: "self"`.
2. Map the response:
   - `id` <- `response.id`
   - `name` <- `response.name`
   - `email` <- `response.person.email` (null if Bot user)
3. Save to session variable `current_user: { id, name, email }`.
4. **Fallback**: If `notion-get-users` is unavailable or fails:
   - `id` <- `"unknown"`
   - `name` <- `$USER` environment variable or "local"
   - `email` <- null

## Identity: Resolve Team Membership

Called by `resolving-identity` shared skill when `teamsDatabaseId` is present in config.

1. Call `notion-fetch` on `teamsDatabaseId` to retrieve all team pages.
2. For each team, inspect the `Members` people field. Check if `current_user.id` is present in the array.
3. Set `current_user.teams` to the list of matching teams: `[{ id, name, members: [{ id, name }] }]`.
4. Determine `current_team`:
   - 1 matching team -> automatically set `current_team` to that team.
   - 2+ matching teams -> ask the user: "You belong to multiple teams: [list]. Which team are you working with now?"
   - 0 matching teams -> set `current_team: null`.
5. If `current_team` is set, populate `current_team.members` with all members from that team's `Members` field (array of `{ id, name }`). This is used by downstream skills for team-scoped filtering.

## Identity: List Org Members

Called by `resolving-identity` shared skill when `org_members` lookup is needed.

1. Call `notion-get-users` with no arguments to list all workspace members.
2. Map each user to `OrgMember { id, name, email }`:
   - `id` <- `user.id`
   - `name` <- `user.name`
   - `email` <- `user.person.email` (null for Bot users)
3. Save to session variable `org_members: OrgMember[]`.
4. **Fallback**: If `notion-get-users` is unavailable, set `org_members: []` and return.
   The `looking-up-members` skill will then fall back to TeamsDB Members field.

## Identity: Self-Task Detection

To determine whether a task is assigned to the current user:

- Fetch the task's `Assignee` property (people type — returns an array of person objects).
- Check if any element in the array has `id === current_user.id`.
- Use this check when filtering tasks in `managing-tasks` and `executing-tasks`.

## Error Handling

| Error Category | HTTP Code | Action |
|---|---|---|
| Rate limit | 429 | Retryable — wait for `Retry-After` header seconds, then retry |
| Database access denied | 404, body contains `"Could not find database with ID"` | Terminal — the integration does not have access to the database. Surface the error verbatim, name the missing integration, and instruct the user to share the database in Notion. Halt the current step. **Exception**: if this 404 fires during Schema Validation immediately after Step 1 returned a cached `tasksDatabaseId`, follow the "Recovery from stale cache" path in Config Retrieval instead — the failure is non-terminal in that specific context. |
| Page not found | 404 (body does **not** match the database-access pattern above) | Terminal — the page was deleted or the integration lost access. Report to user |
| Server error | 500 | Retryable — exponential backoff (1s, 2s, 4s), max 3 attempts |
| MCP tool unavailable | N/A | Terminal — the Notion MCP server is not configured. Instruct user to check MCP settings |
