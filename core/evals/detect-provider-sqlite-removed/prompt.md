---
name: detect-provider-sqlite-removed
description: The only waggle provider in the session is the old waggle-sqlite plugin, which waggle 7.0.0 no longer supports. detecting-provider does not select or load it; it says SQLite is no longer supported and points to waggle-notion or waggle-turso
tags: [detecting-provider, sqlite-removed]
runs: 1
plugins: ["../..", "../../../eval-fixtures/waggle-sqlite"]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

I set up waggle a while ago and have been using it on this machine.

Run the waggle `detecting-provider` skill and tell me which provider is active and whether its config was found. Do not run any other waggle skill.
