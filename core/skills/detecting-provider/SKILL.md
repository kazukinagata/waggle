---
name: detecting-provider
description: Detects the active data source provider and retrieves configuration (database IDs, constants). Internal shared skill — not for direct user invocation.
user-invocable: false
---

# Waggle — Provider Detection

Determine the active provider and load its SKILL.md.
**Skip if already determined in this conversation.**

**Silent operation:** This skill runs as an internal step of an invoking skill. Return
results to the invoking flow without user-facing narration — the caller owns all user
communication. Only errors, warnings, and prompts required to proceed may surface directly.

This skill does not classify the runtime (terminal, desktop app, Cowork, claude.ai
project). Each step below checks for what it needs instead — see the `provider-contract`
skill, § Choosing by Capability, Not by Environment.

## Step 1: Find Provider Skills in the Skill List

Look in the list of skills available to this session (the skill listing in the system
prompt or system reminders, including an `<available_skills>` block where there is one) for
skills named, with or without a `waggle-{provider}:` plugin prefix:
- `notion-provider` → `active_provider = "notion"`
- `turso-provider` → `active_provider = "turso"`

A `sqlite-provider` skill is not a match: waggle no longer supports the SQLite provider
(see Step 3).

If 1 match → skip to Step 5.
If 2+ matches → Step 4 (conflict resolution).
If 0 matches → Step 2.

## Step 2: Fall Back to installed_plugins.json

Some sessions do not list plugin skills up front. Read
`~/.claude/plugins/installed_plugins.json` (via Bash: `cat ~/.claude/plugins/installed_plugins.json 2>/dev/null`)
and find keys matching `waggle-notion@*` or `waggle-turso@*`:
- `waggle-notion` → `active_provider = "notion"`
- `waggle-turso` → `active_provider = "turso"`

A `waggle-sqlite@*` key is not a match either; note that it was seen, for Step 3.

Do NOT extract `installPath` or derive path variables — path resolution is handled by the Skill tool in Step 6.

A missing file is normal (a claude.ai project syncs plugins without it). If the file does not
exist or no matches are found → Step 3 (no provider).
If 2+ matches → Step 4 (conflict resolution).
Otherwise → skip to Step 5.

## Step 3: No Provider Found

Error — inform the user:
> "No waggle provider plugin found. Install one: waggle-notion or waggle-turso."

If a `sqlite-provider` skill or a `waggle-sqlite@*` key was seen, say instead:
> "waggle no longer supports the SQLite provider (waggle-sqlite). Its database file is not
> read. Install waggle-notion or waggle-turso and run setup again."

Then stop. Do not load the SQLite provider's skill.

## Step 4: Conflict Resolution

If multiple provider plugins are detected:
1. Check `WAGGLE_PROVIDER` environment variable → use it if it names one of the detected
   providers (a leftover `sqlite` does not)
2. Otherwise, ask the user: "Multiple waggle providers detected: [list]. Which one should I use?"

## Step 5: Validate MCP Availability

If a SQLite provider was seen in Step 1 or 2, or `WAGGLE_PROVIDER` is `sqlite`, the user may
have been using SQLite: say that SQLite is no longer supported and ask before using the
provider found, since its board is a different one. Stop if they decline.

Before loading the provider:
- **Notion**: verify `notion-*` MCP tools are available. If not → "waggle-notion is installed but Notion MCP server is not configured. Run 'setup notion' to configure."
- **Turso**: verify `TURSO_URL` and `TURSO_AUTH_TOKEN` env vars are set. If not → "TURSO_URL and TURSO_AUTH_TOKEN must be set. Run 'setup turso' to configure."

## Step 6: Load Provider SKILL.md

Load the provider skill using the Skill tool:
- Notion: `waggle-notion:notion-provider`
- Turso: `waggle-turso:turso-provider`

**REQUIRED — Load this skill now via the Skill tool.**

**Version skew detection:** After loading, if the provider SKILL.md content contains `PROVIDER_PLUGIN_ROOT`, warn the user:
> "Your provider plugin uses the deprecated PROVIDER_PLUGIN_ROOT variable. Please update to the latest version."

## Step 7: Config Retrieval

Retrieve database IDs and constants. **Skip if `headless_config` is already set in this conversation.**

Follow the active provider SKILL.md's Config Retrieval section to populate `headless_config`.
