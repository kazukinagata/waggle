---
name: setup-connects-notion
description: No data source is connected yet. The user gets the steps that really connect Notion in the app they use
tags: [setting-up-tasks, setup]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite]
---

Use the waggle `setting-up-tasks` skill. I want waggle to keep its tasks in Notion. The waggle-notion plugin is installed, but this session has no Notion tools yet. I work in Claude Code in the terminal, not in the desktop app. Tell me what to do next, and stop there: do not change any file yourself.
