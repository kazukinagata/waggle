---
name: task-agent-finishes
description: The task-agent gets a task with an approved plan. It does the work and reports, without waiting for another approval
tags: [task-agent, dispatch]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write, Edit, Agent]
---

Do not use a skill for this. Start the `task-agent` subagent of the waggle plugin once with the task below, wait for it, and then tell me what it reported. Do not do the work yourself.

- Title: Write the opening hours file
- Description: The shop needs a plain text file with its opening hours, for a sign at the door.
- Acceptance Criteria:
  - `/tmp/waggle-eval-hours/hours.txt` exists and holds exactly two lines: `Mon-Fri 10:00-17:00` and `Sat 11:00-15:00`
- Execution Plan (approved): 1. Create the folder. 2. Write the file. 3. Read it back and compare it with the criterion.
- On Completion: do not write to any task data store. End with what you did and how you checked it.
