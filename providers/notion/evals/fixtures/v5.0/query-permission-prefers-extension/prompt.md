---
name: query-permission-prefers-extension
description: When the remote connector's notion-query returns a permission error and the Desktop Extension's notion-query is also available, the query flow retries with the extension, never calls the official data-source query (GROW-9455 comment, GROW-9457)
tags: [notion-provider, query, permission-error, grow-9457]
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
