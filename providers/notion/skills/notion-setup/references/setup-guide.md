# Waggle — Notion Provider Setup

This file contains Notion-specific setup steps. It is called by the setting-up-tasks skill
after the active provider has been confirmed as **notion**.

## Step 1: Verify Notion MCP Connection

Call `notion-search` with query "test" to confirm the Notion MCP connection is working.

If it fails, guide the user to set up the Notion MCP in their environment:

**Claude Code:** run `claude mcp add --transport http --scope user notion https://mcp.notion.com/mcp` in a terminal,
then `/mcp` in a new session to sign in, and run the setup skill again. (`mcpServers` in `~/.claude/settings.json` is
not read.)

**claude.ai, Claude Desktop, Cowork:** add the Notion connector in the connector settings and sign in with the Notion
account. Then run the setup skill again.

## Step 1b: Detect Existing Setup

1. Call `notion-search` with query "Waggle Config".
2. **Apply client-side exact-match filter** to the results: keep only entries where `title == "Waggle Config"` (exact, case-sensitive) AND `type == "page"` AND the page is not trashed/archived. Discard partial matches such as `Waggle:Alice`, `Waggle:Bob`, parent pages like `メンバー別：Waggle`, etc. — `notion-search` is a partial-match / semantic search and these false positives are common.
3. If two or more Config pages survive the filter, ask the user which one to use, showing for each its URL, the page it sits under, and when it was created and last edited and by whom (as far as the search result or a `notion-fetch` of the page shows them). Never pick one yourself. When no one can answer (an unattended run), report the candidates the same way and stop: change nothing. Otherwise continue with the chosen page.
4. If a Config page survives the filter -> enter **Migration Mode**:

### Migration Mode

a. Fetch the Config page body via `notion-fetch` and parse the JSON code block. Display the current configuration to the user.

b. **Check Teams DB entries**:
   - Fetch teams from `teamsDatabaseId`. Count entries.
   - 0 entries -> Guide the user to Step 4c (Register Initial Teams) of the normal setup flow.
   - 1+ entries -> Display team list and ask if any updates are needed.

c. **Check Sprints DB Team relation**: If `sprintsDatabaseId` exists in config:
   - Fetch the Sprints DB schema via `notion-fetch`.
   - If no `Team` field exists -> add it: `ADD COLUMN "Team" RELATION('<TEAMS_DS_ID>')`

d. **Tasks DB Team relation**: If a `Team` relation field exists on the Tasks DB:
   - Inform: "The Team field on Tasks is no longer used by the plugin. It will remain in Notion but the plugin will not read or write it."

e. Remember the ID of the Config page chosen above as in Step 5c, and replace any older `<waggle-config>` block the way Step 5c says (one that holds database IDs or points to a different page).

f. Report: "Migration complete. Your setup has been updated to the latest plugin version."

5. If no Config page survives the filter -> proceed with normal new setup flow below. Note: workspaces still using the legacy "Agentic Tasks Config" page name (pre-2.6.0) should manually rename that page to "Waggle Config" before re-running setup; the legacy-name fallback was removed in 2.6.0.

## Step 2: Choose Parent Page Location

### 2a: List available teamspaces

Call `notion-get-teams` to retrieve available teamspaces and display them to the user.

### 2b: Ask the user for a shared parent page

Ask the user:
> "Where should I create the Waggle workspace? To ensure all team members can discover the configuration, please specify an existing **page** inside a shared teamspace (e.g. a page name or URL).
>
> **Note:** Please choose a normal page, not a database. If you want it directly under a teamspace root, first create a new empty page there in the Notion UI, then tell me its name."

Show the teamspaces retrieved in 2a as reference.

**Edge case — no teamspaces found (solo user):**
If `notion-get-teams` returns no results, the workspace likely has a single user. In this case, inform the user that creating at the workspace root will make the page private and only visible to them, then allow root creation:
> "No shared teamspaces were found. Creating at the workspace root will make the page private (only visible to you). Is that OK?"

### 2c: Resolve and validate the specified page

1. Use `notion-search` to find the page the user specified.
2. **Reject databases:** If the search result's type is `database`, do NOT use it. Inform the user that databases cannot be used as a parent and ask them to choose a normal page instead.
3. If the search returns multiple matches, ask the user to disambiguate.
4. **Verify with `notion-fetch`:** Call `notion-fetch` on the selected page ID to confirm it is a page and to retrieve its ancestor path.
5. **Show the actual hierarchy:** Display the ancestor path (e.g. "Teamspace > Company Home > Office Manual > **Selected Page**") to the user and ask them to confirm this is the correct location. This is important because `notion-search` results do not show the full hierarchy, which can be misleading.

Once confirmed, note the page ID as `TARGET_PARENT_PAGE_ID`.

## Step 3: Create Parent Page

Create a parent page using `notion-create-pages`:
- Title: "Waggle" (or as specified by user)
- Parent: `{ "page_id": "<TARGET_PARENT_PAGE_ID>" }` (always use the resolved page ID from Step 2c; only omit for solo users who accepted the private-root fallback)

Note the returned page ID as `PARENT_PAGE_ID`.

## Step 4: Create Databases

Create each database using `notion-create-database` with `PARENT_PAGE_ID` as the parent.

**IMPORTANT: Relations must be added AFTER creating the database, one at a time via `notion-update-data-source`.** Do NOT include relations in the initial `notion-create-database` call — add them separately in Step 4b. Adding multiple relations in a single `notion-update-data-source` call causes an internal server error; each relation must be its own call.

### Step 4a: Create databases (no relations yet)

#### Tasks Database

Create with all non-relation fields:

| Property | Type | Config |
|---|---|---|
| Title | title | — |
| Description | rich_text | — |
| Acceptance Criteria | rich_text | — |
| Status | select | Options: Backlog, Ready, In Progress, In Review, Done, Blocked, Cancelled |
| Priority | select | Options: Urgent, High, Medium, Low |
| Executor | select | Options: ai, human |
| Requires Review | checkbox | — |
| Execution Plan | rich_text | — |
| Working Directory | rich_text | — |
| Session Reference | rich_text | — |
| Dispatched At | date | — |
| Agent Output | rich_text | — |
| Error Message | rich_text | — |
| Context | rich_text | — |
| Artifacts | rich_text | — |
| Repository | url | — |
| Start Date | date | — |
| Due Date | date | — |
| Tags | multi_select | — |
| Assignee | people | — |
| Issuer | people | Who created/initiated this task |
| Branch | rich_text | Git branch name. Set when using git worktree with Executor=cli |

Note the returned data source ID as `TASKS_DS_ID`.

#### Teams Database

Create with: Name (title), Members (people)

Note the returned data source ID as `TEAMS_DS_ID`.

#### Intake Log Database

Create with:

| Property | Type | Config |
|---|---|---|
| Message ID | title | — |
| Tool Name | select | Options: slack, teams, discord |
| Processed At | date | — |

Note the returned data source ID as `INTAKE_LOG_DS_ID`.

### Step 4b: Add relations one at a time

**Each `notion-update-data-source` call must contain exactly ONE `ADD COLUMN` statement.** Multiple statements in one call will fail with a 500 error.

Add the following relations in separate calls:

1. Tasks <- `Blocked By` -> Tasks (self): `ADD COLUMN "Blocked By" RELATION('<TASKS_DS_ID>', DUAL 'Blocking' 'blocking')`
2. Tasks <- `Parent Task` -> Tasks (self): `ADD COLUMN "Parent Task" RELATION('<TASKS_DS_ID>', DUAL 'Sub-tasks' 'subtasks')`
3. Tasks <- `Group Anchor` -> Tasks (self): `ADD COLUMN "Group Anchor" RELATION('<TASKS_DS_ID>')`

`Blocked By` and `Parent Task` (two-way since v3.11.0) show their reverse direction in separate properties,
`Blocking` and `Sub-tasks`, so people can see a task's dependents and children in Notion. Linking from either
side writes the other side correctly. waggle reads only `Blocked By` and `Parent Task`. Never name the reverse
property the same as the relation itself (e.g. `DUAL 'Blocked By' ...`): that syncs the property to itself, every
link then points both ways, and waggle's dependency and hierarchy checks break.

`Group Anchor` (v3.10.0+) is one-way and holds at most one task. If the workspace lets you, set the relation's
limit to 1 page in the Notion UI (property settings → Limit); waggle checks the limit before writing either way.

### Step 4c: Register Initial Team(s)

1. Ask the user: "Would you like to register your team? Enter a team name and its members (e.g. 'Backend Team: Alice, Bob'). You can add multiple teams. Type 'skip' to skip this step."
2. If the user provides team info:
   a. Call `notion-get-users` (no arguments) to list all workspace members.
   b. For each member name provided, match against the workspace members list (case-insensitive partial match).
   c. If a name is ambiguous (multiple matches), ask the user to confirm which member.
   d. Create the team page in Teams DB via `notion-create-pages`: Name = team name, Members = resolved user IDs.
   e. Ask: "Would you like to add another team?" and repeat if yes.
3. Recommend at least 1 team. If 0 teams are registered, warn: "No teams registered. Team-scoped features (sprint planning, standup, etc.) will not filter by team."

## Step 5: Create Config Page

Create a page using `notion-create-pages` under `PARENT_PAGE_ID`:
- Title: "Waggle Config"
- Body: a code block (language: `json`) containing:

```json
{
  "tasksDatabaseId": "<TASKS_DB_ID>",
  "teamsDatabaseId": "<TEAMS_DB_ID>",
  "intakeLogDatabaseId": "<INTAKE_LOG_DB_ID>"
}
```

Replace the placeholders with the actual IDs from Step 4.

After the JSON block, append the following as plain text:

```
**WARNING: Do not rename this page.** The plugin discovers configuration by searching for a page titled "Waggle Config". Renaming it will break auto-discovery for all team members.

## Schema Contract
- Core fields: Do not rename or delete (skills depend on them)
- Extended fields: May be renamed or deleted (some features will stop working)
- User-defined fields: Fully customizable (add Sprint, Epic, Story Points, etc. as needed)
```

## Step 5b: Configure Notion API Token (Recommended for Claude Code)

For faster task queries with server-side filtering (by assignee, status, etc.), set up a Notion internal integration:

1. Go to https://www.notion.so/profile/integrations
2. Click **New integration**
3. Name: `Waggle CLI`
4. Select the workspace that contains your Waggle databases
5. Capabilities: **Read content** (minimum required). Also enable **Update content** (relation updates) and **Insert content** (page-body image upload) to use the full feature set — without Insert content, image uploads fail with `403 restricted_resource`.
6. Click **Submit** and copy the **Internal Integration Secret** (`ntn_...`)

Then connect the integration to your databases:

1. Open the **Waggle** parent page in Notion
2. Click **...** menu -> **Connections** -> **Connect to** -> select **Waggle CLI**

Finally, set the token as an environment variable:

**Claude Code** — add to `~/.claude/settings.json`:
```json
{
  "env": {
    "NOTION_TOKEN": "ntn_xxxxxxxxxxxxx"
  }
}
```

**Shell profile** — add to `~/.bashrc` or `~/.zshrc`:
```bash
export NOTION_TOKEN="ntn_xxxxxxxxxxxxx"
```

This step is optional — the plugin works without it using MCP-only queries, but server-side filtering is significantly faster for large task databases.

## Step 5c: Remember where the Config page is

The Config page is the only source of the settings: every session reads the database IDs from it, so a change on the page reaches every member. To let later sessions skip the Notion search, remember only the page's ID (see the `provider-contract` skill, § Config Storage):

```
<waggle-config>
{"configPageId": "<Config page ID from Step 5>"}
</waggle-config>
```

Never put database IDs in this block.

If another `<waggle-config>` block already exists — one that holds database IDs or points to a different page — replace it where it is, so it does not compete with this one: in a memory you can write to, replace it yourself (if it points to a different page that is still a valid Config page, only after the user confirms — others may share that memory and the search may not show them that page); in instructions or a `CLAUDE.md`, tell the user where it is and show the block to put in its place.

- If this session has a memory you can write to, save the block there.
- Otherwise show it and ask the user to paste it into their instructions (claude.ai or Cowork Global Instructions) or `~/.claude/CLAUDE.md`.

### Subsequent runs

`notion-provider` Config Retrieval fetches the page the block points to and reads the settings from it. Without the block (or when it points to a page that is gone), it searches for the page and offers to remember it then. Database IDs kept in an older `<waggle-config>` block and the `WAGGLE_NOTION_*` environment variables are not read.

## Step 6: Verify

Ask the user to confirm:
> "Setup complete! I've created the Waggle workspace in Notion with Tasks, Teams, and Intake Log databases, and a Config page storing the database IDs. Would you like me to create a test task to verify everything is working?"

If yes, create a test task using `notion-create-pages` with the Tasks database as parent:
- Title: "Test task — delete me"
- properties: `{"Status": "Ready", "Priority": "Medium"}`

Tell the user setup is complete and they can start using:
- Natural language task management (`managing-tasks` skill)
