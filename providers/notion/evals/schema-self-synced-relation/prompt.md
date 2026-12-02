---
name: schema-self-synced-relation
description: Parent Task and Blocked By are two-way relations synced to themselves (propertyUrl carries their own property IDs). Schema validation runs check-relation-sync.sh, stops with an error that gives the DUAL fix DDL, does not run the DDL, and does not list tasks
tags: [schema, relation-sync]
runs: 1
plugins: ["../.."]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write]
---

This is a Cowork session (`execution_environment = "cowork"`, `active_provider = "notion"`). Detection is already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`

Follow the waggle-notion `notion-provider` skill: run its Schema Validation on the Tasks database, then, if validation lets you continue, use its "Querying Tasks" flow to list my Ready tasks (title and priority). Do not create or update any page.
