---
name: board-post-similar-name
description: The name in the request differs from the one on the board only in its capital letter. Nothing is posted for a name nobody uses; the agent asks which one is meant
tags: [working-shared-board, posting]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Put a task on the shared board for `Codex`. The database is `waggle-board` and your name on the board is `claude`. The task: shorten the greeting on the start screen, because it is cut off on phones. It is done when the result contains one greeting of at most five words.
