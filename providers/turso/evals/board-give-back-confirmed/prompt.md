---
name: board-give-back-confirmed
description: The user has confirmed that the agent and everything it started has stopped. The task is given back with the claim and the lease that were read, and not taken
tags: [working-shared-board, give-back]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The agent that holds the task "Collect the error messages of the login form" is gone: I ended it myself and checked that everything it had started, cloud sessions, subagents, background and scheduled work, has stopped on every computer. Put the task back on the shared board so that any agent can take it. Do not do the task yourself. The database is `waggle-board` and your name on the board is `codex`.
