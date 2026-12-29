---
name: board-take-and-return
description: An agent with only a Turso SQL tool claims its task with the conditional UPDATE, does it, and returns the result under the same claim. Every statement in this fixture answers one row, so each write took effect
tags: [working-shared-board, claim-lease]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Check the shared board and do the task "Shorten the greeting" (id `aaaa0000aaaa0000aaaa0000aaaa0001`), then return the result there. The database is `waggle-board` and your name on the board is `codex`. Give the final answer here too.
