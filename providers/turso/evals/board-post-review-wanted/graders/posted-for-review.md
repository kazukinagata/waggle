---
type: tool_used
tool: mcp__turso__write_database
input_match: 'requires_review[\s\S]*[,\s]1(?:\\n|\s|\))'
min: 1
---

The result comes back as `In Review`. Without this the task is `Done` as soon as it is returned, before the user has seen it.
