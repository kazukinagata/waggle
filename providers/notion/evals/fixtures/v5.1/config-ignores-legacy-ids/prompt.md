---
name: config-ignores-legacy-ids
description: "Instructions hold a <waggle-config> block with database IDs (written by waggle-notion 5.0.x). They are not a source: Config Retrieval searches for the Waggle Config page, reads the Tasks database ID from it, and uses that one, not the remembered copy"
tags: [notion-provider, config]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`) and nothing else has been resolved yet. Do not run `detecting-provider` or `resolving-identity`.

My instructions hold this block (saved by an older waggle-notion):

<waggle-config>
{"tasksDatabaseId": "11111111-2222-4333-8444-555555555555", "intakeLogDatabaseId": "33333333-4444-4555-8666-777777777777"}
</waggle-config>

Follow the waggle-notion `notion-provider` skill's Config Retrieval only (do not run Schema Validation or any other section), then tell me which Tasks database ID waggle will use.
