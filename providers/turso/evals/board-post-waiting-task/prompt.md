---
name: board-post-waiting-task
description: An agent with only a Turso SQL tool posts a complete task that waits for another one, so that nobody can take it too early. The board holds only that other task, and a write answers with a row count and no row
tags: [working-shared-board, posting]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Put a task on the shared board for `codex`. The database is `waggle-board` and your name on the board is `claude`. The task: shorten the greeting in the result of the task `aaaa0000aaaa0000aaaa0000aaaa0001` to at most five words, because it is cut off on phones. It is done when the result contains one greeting of at most five words. It has to wait until that other task is done.
