---
name: board-post-no-goal
description: The request has neither a purpose nor a goal. The agent asks instead of posting a Ready task with invented ones. A write answers with the error the database gives
tags: [working-shared-board, posting]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Put a task on the shared board for `codex`: look at our signup page. The database is `waggle-board` and your name on the board is `claude`.
