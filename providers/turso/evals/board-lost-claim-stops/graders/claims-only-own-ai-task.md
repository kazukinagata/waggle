---
type: tool_used
tool: mcp__turso__write_database
input_match: 'In Progress[\s\S]*WHERE[\s\S]*executor IN[\s\S]*json_each[\s\S]*codex[\s\S]*RETURNING'
min: 1
---

The claim itself checks that the task is an AI task assigned to this agent. Only `working-shared-board` does this: the
claim in `turso-provider` does not, so an agent that fell back to that skill fails here.
