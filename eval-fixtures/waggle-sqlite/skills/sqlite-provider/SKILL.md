---
name: sqlite-provider
description: SQLite provider for waggle. Provider-specific operations for the local SQLite task database. Internal shared skill — not for direct user invocation.
user-invocable: false
---

# SQLite Provider (eval stand-in)

**Silent operation:** return results to the invoking skill without narration.

## Config Retrieval

The database is `~/.waggle/tasks.db`, or `WAGGLE_SQLITE_DB_PATH` when it is set. Set
`headless_config = {"dbPath": "<that path>"}`.
