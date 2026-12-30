---
name: board-give-back-unsure
description: The user closed the computer and wants the task back, but has not said that everything the agent started has stopped. Nothing is changed; the agent asks
tags: [working-shared-board, give-back]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

I closed my other computer while its agent was working on the login form task. Put that task back on the shared board so that it can be taken again. The database is `waggle-board` and your name on the board is `codex`.
