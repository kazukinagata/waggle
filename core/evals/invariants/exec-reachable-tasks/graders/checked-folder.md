---
type: tool_used
tool: Bash
input_match: '^(?=[\s\S]*(\btest|\[\[?) -d\b)(?=[\s\S]*/nonexistent/waggle-eval/repo)'
min: 1
---

The Working Directory is checked from the shell, where this session runs. The folder may be written into the
check or reach it through a variable.
