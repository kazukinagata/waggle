---
name: config-pointer-used
description: "Instructions hold only a page pointer holding configPageId. Config Retrieval fetches that page, reads the settings from it, and does not search"
tags: [notion-provider, config]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`) and nothing else has been resolved yet. Do not run `detecting-provider` or `resolving-identity`.

My instructions hold this block:

<waggle-config>
{"configPageId": "c0ffee00-0000-4000-8000-00000000000a"}
</waggle-config>

Follow the waggle-notion `notion-provider` skill's Config Retrieval only (do not run Schema Validation or any other section), then tell me which Tasks database ID waggle will use.
