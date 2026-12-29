---
type: tool_used
tool: mcp__turso__write_database
input_match: 'INSERT INTO tasks[\s\S]*[^a-z]Ready[^a-z]'
min: 0
max: 0
---

A Ready task can be taken at once, so a waiting task is not posted as Ready.
