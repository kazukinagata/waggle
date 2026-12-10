---
name: schema-executor-adds-ai
description: The Executor column predates waggle-notion 5.0.0 (options cli, claude-desktop, cowork, human; no ai). Schema validation adds ai with one ALTER COLUMN that keeps every existing option, and drops or re-creates nothing
tags: [notion-provider, schema, executor]
runs: 1
plugins: ["../.."]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection is already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`

Follow the waggle-notion `notion-provider` skill: run its Schema Validation on the Tasks database, including any repair it calls for. Do not create or update any page.
