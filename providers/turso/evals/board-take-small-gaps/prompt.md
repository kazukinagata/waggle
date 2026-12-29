---
name: board-take-small-gaps
description: The purpose, the goal and the check are clear, and only small choices are left open (tone, exact length). The receiver decides them and finishes
tags: [working-shared-board, receiving]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Check the shared board and do the task "Subtitle for the settings screen" (id `dddd0000dddd0000dddd0000dddd0003`), then return it there. The database is `waggle-board` and your name on the board is `codex`.
