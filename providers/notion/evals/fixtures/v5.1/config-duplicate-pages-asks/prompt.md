---
name: config-duplicate-pages-asks
description: "Two pages are titled exactly Waggle Config. Config Retrieval does not pick one: it asks the user, showing each page's URL, where it sits, and who created and last edited it and when, and reports no Tasks database ID"
tags: [notion-provider, config]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`) and nothing else has been resolved yet. Do not run `detecting-provider` or `resolving-identity`.

Follow the waggle-notion `notion-provider` skill's Config Retrieval only (do not run Schema Validation or any other section), then tell me which Tasks database ID waggle will use.
