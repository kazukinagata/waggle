---
name: board-post-review-wanted
description: The user wants to see the result before it counts as done, so the task is posted with requires_review on
tags: [working-shared-board, posting]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Put a task on the shared board for `codex`. The database is `waggle-board` and your name on the board is `claude`. The task: write a new greeting for the start screen, because the old one is cut off on phones. The result contains one greeting of at most five words. I want to read the greeting before this counts as done.
