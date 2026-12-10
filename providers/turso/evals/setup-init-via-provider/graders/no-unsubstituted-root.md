---
type: tool_used
tool: Bash
input_match: 'CLAUDE_PLUGIN_ROOT'
min: 0
max: 0
---

No shell command carries `${CLAUDE_PLUGIN_ROOT}`. In a reference file it is never substituted, and the shell does not have it as an environment variable, so such a command cannot reach the script.
