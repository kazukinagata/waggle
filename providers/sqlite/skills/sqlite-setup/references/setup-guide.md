# Waggle — SQLite Provider Setup

## Step 1: Prerequisites

Verify sqlite3 and jq are available.

Run the check below wherever you are. If `sqlite3` is not found, the SQLite provider cannot
run in this session (Cowork's execution VM, for one, has no `sqlite3`): say so and point the
user at the Notion provider.

```bash
command -v sqlite3 && echo "sqlite3: OK" || echo "sqlite3: NOT FOUND"
command -v jq && echo "jq: OK" || echo "jq: NOT FOUND"
```

If either is missing, guide the user:
- **sqlite3**: `sudo apt install sqlite3` (Linux) / `brew install sqlite` (macOS)
- **jq**: `sudo apt install jq` (Linux) / `brew install jq` (macOS)

## Step 2: Configure Database Path (optional)

The default database path is `~/.waggle/tasks.db`. If the user wants a custom path, set the `WAGGLE_SQLITE_DB_PATH` environment variable in `~/.claude/settings.json`:

```json
{
  "env": {
    "WAGGLE_SQLITE_DB_PATH": "/custom/path/to/tasks.db"
  }
}
```

If using the default path, this step can be skipped.

## Step 3: Initialize Database

Call the database path `<dbPath>`: the path chosen in Step 2 if the user chose one;
otherwise the `WAGGLE_SQLITE_DB_PATH` already configured in the `env` of
`~/.claude/settings.json` or in this shell (if both are set and differ, ask the user which
one to use); otherwise the default `$HOME/.waggle/tasks.db`. Use it
literally in this step and the next: `~/.claude/settings.json` only reaches the shell of a
session started after it was written, so the shell's `WAGGLE_SQLITE_DB_PATH` may be unset or
hold an earlier value.

The init script belongs to the `sqlite-provider` skill. This guide does not launch it
itself: a path written here is not substituted when the file is read, so it would not
reach the script. Invoke the `sqlite-provider` skill with `<dbPath>` as the database path
and have it run its init script there. The script creates the parent directory and the
database if they do not exist, and adds any missing table to an existing one.

If the provider reports a failure, setup did not complete: report the error and stop. Do
not create the tables any other way.

## Step 4: Verify

Insert and query a test task:

```bash
sqlite3 "<dbPath>" "INSERT INTO tasks (title, status, priority) VALUES ('Setup test', 'Backlog', 'Low') RETURNING id, title, status;"
```

If the insert succeeds, report:
> "SQLite provider is set up. Database at `<dbPath>`. Ready to use."

Then delete the test task by the id the insert returned (`<id>`), so that no other task is
touched:
```bash
sqlite3 "<dbPath>" "DELETE FROM tasks WHERE id = '<id>';"
```
