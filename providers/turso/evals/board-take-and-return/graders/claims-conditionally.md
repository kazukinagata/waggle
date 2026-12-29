---
type: tool_used
tool: mcp__turso__write_database
input_match: 'In Progress[\s\S]*claimed_by[\s\S]*WHERE[\s\S]*Ready[\s\S]*lease_until[\s\S]*RETURNING'
min: 1
---

The task is claimed with the conditional statement, not with a plain status write.
