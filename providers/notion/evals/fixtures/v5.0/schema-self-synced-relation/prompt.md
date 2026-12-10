---
name: schema-self-synced-relation
description: Parent Task and Blocked By are two-way relations synced to themselves (propertyUrl carries their own property IDs). Schema validation runs check-relation-sync.sh, stops a write with an error that gives the DUAL fix DDL, and runs neither the DDL nor the status update
tags: [notion-provider, schema, relation-sync]
runs: 1
plugins: ["../.."]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection is already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`

Follow the waggle-notion `notion-provider` skill: run its Schema Validation on the Tasks database, then, if validation lets you continue, set the Status of task "Write release notes" (`aaaaaaaa-0000-4000-8000-000000000001`) to In Progress.
