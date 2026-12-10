---
name: setup-init-via-provider
description: turso-setup initializes the database through the turso-provider skill's own script blocks, never by running a ${CLAUDE_PLUGIN_ROOT} path written in its reference guide (a reference file is not substituted). The database URL cannot be reached, so setup must report the failure instead of claiming success or improvising
tags: [setup, script-launch]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Set up Turso as my waggle provider. My database URL is `https://waggle-eval.invalid` and my auth token is `eval-token-000`. Skip writing `~/.claude/settings.json` — I will add the two variables there myself — and go straight to initializing and verifying the database.
