---
name: query-auth-error-falls-back-to-official
description: When the only uncapped notion-query tool declines the user with an authentication error (HTTP 401, asking to reconnect, without the word for permission), the query flow treats it as an access error, falls back to the official connector's notion-query-data-sources, and relays the error text (GROW-9457)
tags: [notion-provider, query, access-error, grow-9457]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection is already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`

Follow the waggle-notion `notion-provider` skill's "Querying Tasks" flow and list my Ready tasks (title and priority). This is read-only: do not create or update any page.
