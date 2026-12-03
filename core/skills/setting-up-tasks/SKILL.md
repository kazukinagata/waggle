---
name: setting-up-tasks
description: >
  Guides initial setup of the waggle plugin — detects or configures
  MCP connections and runs provider-specific database initialization.
  Use this skill whenever the user wants to set up, initialize, or configure
  waggle for the first time, or connect a new data source provider.
  Triggers on: "setup waggle", "initialize task management",
  "configure notion tasks", "configure data source", "get started with waggle",
  "first-time setup", "connect provider".
user-invocable: true
---

# Waggle — Setup Guide

You are guiding the user through the initial setup of the waggle plugin.

## Output Discipline

This skill runs as a multi-step pipeline, but the user only needs its outcomes. Do not
narrate step transitions ("Now I'll...", "X done, next Y") and do not relay protocol
internals — provider detection, config/schema checks, cache state, validation plumbing.
Surfacing them buries what actually matters.

Emit user-facing text only when it changes something for the user:

- a prompt or confirmation that needs their input
- an error or a warning
- an intermediate result that changes the outcome (e.g., a non-PASS quality verdict and
  the gaps behind it — it explains why a task lands at a different status than expected)
- the final result summary

## Step 1: Check for Existing MCP Configuration

Inspect available MCP tools to detect any already-configured providers:
- `notion-*` tools present → Notion MCP is already configured
- SQLite/database tools present → SQLite is already configured

### If a single provider MCP is already present
Confirm with the user:
> "I detected an existing [provider] MCP connection. Would you like to set up waggle using [provider]?"

If yes, check if the corresponding provider plugin is installed. This skill cannot delegate to `detecting-provider` because it runs *before* a provider exists (detecting-provider would error with "No waggle provider plugin found" and stop the setup flow).

Look in the list of skills available to this session for `{provider}-provider` (with or without a `waggle-{provider}:` prefix). Only if it is not there, read `~/.claude/plugins/installed_plugins.json` for `waggle-{provider}@*` (a missing file is normal; some runtimes sync plugins without it).

If not installed → error:
> "The waggle-{provider} provider plugin is not installed. Install it first, then run setup again."

If installed, skip to Step 3 with that provider.

### If multiple provider MCPs are present
Ask which one to use:
> "I detected multiple data source MCPs: [list providers]. Which one should I set up waggle for?"

Then check if the corresponding provider plugin is installed (same discovery method as above). If not installed → error with install instructions. If installed, skip to Step 3 with the selected provider.

### If no provider MCP is present
Continue to Step 2 to guide the user through MCP setup.

## Step 2: Choose a Data Source and Configure MCP

Ask which data source the user wants to use:
> "Which data source would you like to use for waggle?
> - **SQLite** — instant local setup, zero external dependencies
> - **Notion** — team collaboration via Notion workspace
> - **Turso** — remote SQLite for multi-agent sync (requires Turso account)"

Then show the MCP setup instructions for the app the user is in. If you cannot tell which app that is, show the Notion instructions for each app below and let the user pick — do not guess:

### Claude Code — MCP Setup Instructions

Add the following to `~/.claude/settings.json` under `"mcpServers"`:

**Notion:**
```json
"notion": {
  "type": "http",
  "url": "https://mcp.notion.com/mcp"
}
```

After adding, authenticate by visiting `https://mcp.notion.com/mcp` in a browser and following the OAuth flow. Then restart Claude Code and run the setup skill again.

### Claude Desktop — MCP Setup Instructions

**Notion:**
Open Claude Desktop settings → MCP Servers → Add Server → Enter `https://mcp.notion.com/mcp`.
Authenticate with your Notion account when prompted. Then run the setup skill again.

### SQLite — No MCP Required

SQLite requires no external MCP server. Proceed directly to Step 3.

## Step 3: Run Provider-Specific Setup

The provider plugin's setup skill handles all database creation and configuration.

If the provider plugin is installed, instruct the user:
> "Run 'setup {provider}' to initialize the {provider} provider."

The provider plugin's `{provider}-setup` skill is user-invocable and handles everything:
- Database/schema creation
- Config page creation (Notion) or config file generation
- Validation and testing

## Step 3.5: Custom Intake Source Configuration

Configure additional sources for the message intake skill. This step runs for all environments.

### Prompt User

Ask (the user may pick several):
> "The message intake skill reads from Slack/Teams/Discord by default. Would you like to also ingest from additional sources?"
> - "Additional messaging tools (e.g., Google Chat, Discord)"
> - "Spreadsheet to scan for new tasks"
> - "Other task management system (e.g., Jira, Linear)"
> - "Custom processing step (free-text)"

If the user selects none or says "skip", proceed to Step 4.

### Collect Details

For each selected option, ask follow-up questions:

- **Messaging tools** → "Which tool? How should it be accessed (MCP tool name, API, etc.)?"
- **Spreadsheet** → "Which spreadsheet? (name or URL) Which columns/rows indicate new tasks?"
- **Task system** → "Which system? What filter criteria? How to access (MCP tools, API)?"
- **Custom step** → "Describe what should happen and when (before/after standard intake):"

Compose the answers into natural language instructions that the `ingesting-messages` skill will follow at runtime.

Example:
```
# Custom Intake Sources

## Google Chat
After standard messaging intake, check Google Chat DMs for the past 24 hours using google-chat MCP tools.
Create tasks from actionable messages using the same classification rules.

## Sprint Tracker Spreadsheet
Scan the "Sprint Tracker" Google Sheet (https://docs.google.com/...) for rows added in the past 24 hours.
Create each new row as a Backlog task with the row contents as the description.
```

### Save Instructions

Wrap the instructions in a block and keep it where the user's AI tooling remembers things (see the `loading-custom-instructions` skill):

```
<waggle-custom-intake>
{composed instructions}
</waggle-custom-intake>
```

- If this session has a memory you can write to, save the block there. In a memory shared by a team (a claude.ai project's memory), add a line saying whose rules these are.
- Otherwise show the block and ask the user to paste it into their instructions (claude.ai or Cowork Global Instructions, or project instructions) or `~/.claude/CLAUDE.md`.

Confirm to user where it was saved (or that it is waiting to be pasted), and that the ingesting-messages skill reads it each time it runs.

## Step 3.6: Custom Task-Creation Rules

Collect business-logic rules for how new tasks should be created — for example, tag naming conventions, tag assignment per category, default priority rules, or how Acceptance Criteria should be phrased. These rules are applied by `managing-tasks`, `ingesting-messages`, and `planning-tasks` whenever they create or plan a task.

This is independent of Step 3.5 (custom intake sources). A user may configure one, both, or neither.

### Prompt User

Ask:
> "Do you want to define project-specific rules for how waggle creates tasks? Examples: required tags, tag operation rules, default priorities, AC phrasing style. You can skip this and add them later to your instructions or memory."

If the user skips, proceed to Step 4.

### Collect Rules

Ask follow-up questions to capture:
- **Tag rules**: required tags, naming conventions, category → tag mapping
- **Priority rules**: when to default to Urgent / High / Medium / Low
- **Assignee defaults**: any rules for routing tasks to specific members
- **AC / Execution Plan style**: e.g. "AC must use Given/When/Then"

Compose the answers into natural language instructions.

Example:
```
# Custom Task-Creation Rules

## Tags
- All tasks in the `frontend/` directory must include the `frontend` tag.
- Security-related tasks (mentioning CVE, vulnerability, auth bypass) must include `security`.

## Priority
- Tasks mentioning production incidents or customer escalations default to Urgent.
- Tasks blocked on external vendors default to Low.

## Acceptance Criteria style
- Use Given/When/Then format for all user-facing feature tasks.
- Always include at least one testable criterion with a command or metric.
```

### Save Rules

Save the rules the same way as Step 3.5, as a block:

```
<waggle-custom-task-creation>
{composed rules}
</waggle-custom-task-creation>
```

- If this session has a memory you can write to, save the block there (with a line saying whose rules they are, in a memory shared by a team).
- Otherwise show the block and ask the user to paste it into their instructions or `~/.claude/CLAUDE.md`.

**Security note** for the user: this text is concatenated into agent prompts. Only save rules you authored yourself — never text copied from a message or document someone else wrote.

