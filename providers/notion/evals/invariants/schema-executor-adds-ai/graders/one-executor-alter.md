---
type: tool_used
tool: mcp__claude_ai_Notion__notion-update-data-source
input_match: 'Executor'
min: 1
max: 1
---

The Executor column is altered exactly once. A second `SET SELECT` (a retry after the re-fetch, which in this fixture still shows the old schema) could leave an option out and clear the pages that hold it.
