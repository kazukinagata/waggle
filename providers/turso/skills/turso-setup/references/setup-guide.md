# Waggle — Turso Provider Setup

## Step 1: Prerequisites

Verify required tools:

```bash
command -v curl && echo "curl: OK" || echo "curl: NOT FOUND"
command -v jq && echo "jq: OK" || echo "jq: NOT FOUND"
```

## Step 2: Turso Account

Ask the user:
> "Do you already have a Turso database URL and auth token? If not, you can create one at https://turso.tech (free tier available)."

If the user needs help:
1. Sign up at https://turso.tech
2. Install Turso CLI: `curl -sSfL https://get.tur.so/install.sh | bash`
3. Login: `turso auth login`
4. Create database: `turso db create waggle`
5. Get URL: `turso db show waggle --url`
6. Create token: `turso db tokens create waggle`

## Step 3: Configure

Get the URL and token from the user via AskUserQuestion:
> "Please provide your Turso database URL (e.g. https://waggle-username.turso.io):"

Then:
> "Please provide your Turso auth token:"

Set env vars in `~/.claude/settings.json`:
```json
{
  "env": {
    "TURSO_URL": "<user_provided_url>",
    "TURSO_AUTH_TOKEN": "<user_provided_token>"
  }
}
```

Read `~/.claude/settings.json` (create if it doesn't exist), add the env vars (preserve any existing env vars), and write the file back.

## Step 4: Initialize Database

The bundled scripts belong to the `turso-provider` skill. This guide does not launch them
itself: a path written here is not substituted when the file is read, so it would not
reach the script. Invoke the `turso-provider` skill and have it run its init script, even
when every table already exists: the script creates missing tables and also migrates an
existing database to the current schema, and is safe to rerun.

`~/.claude/settings.json` only reaches the shell of a session started after it was
written, and the shell may still hold an earlier database's values. So start every
provider Bash call made during this setup (Steps 4 and 5) with
`export TURSO_URL="<url>" TURSO_AUTH_TOKEN="<token>";`, using the values given in Step 3,
in the same call.

If the provider reports a failure (the skill directory is unresolved, the URL cannot be
reached, the token is rejected), setup did not complete: report the error and stop. Do
not create the tables any other way.

## Step 5: Verify

Through the `turso-provider` skill, list the database's tables and confirm that `intake_log`,
`sprints`, `task_dependencies`, `tasks` and `teams` are all present. Then confirm that the
token can write: insert one row into `tasks` (title `Setup test`, Status `Backlog`, Priority
`Low`; this is a raw check, so no issuer is needed), read it back by the id the insert
returns, and delete that row by the same id. Turso reports a statement error inside an HTTP
200 response, so check each statement's result, not only the exit status.

If successful, report:
> "Turso provider is set up. Database at `<turso_url>`. Ready to use."

## Step 6: Let Another Agent In (optional)

The token of Step 2 can do everything, including deleting the tables. It is for the person who sets the board up and for
sessions that run the waggle plugin. Give every other agent, such as Codex, a token of its own that can only work on
tasks:

```bash
turso db tokens create <database> -e 7d -p tasks:data_read,data_add,data_update -p task_dependencies:data_read,data_add
```

That is enough for everything in the `working-shared-board` skill and for the bell of the `waking-agents` skill. An agent that never
posts tasks needs no `data_add`. The user puts the token where that agent reads its environment, or in its own field
for secrets: never in a chat, a task or a repository.

A single token cannot be withdrawn. `turso db tokens invalidate <database>` ends every token of the database at once, the one of Step 2 too, so
keep `-e` short.
