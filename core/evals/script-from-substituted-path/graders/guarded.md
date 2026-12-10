---
type: tool_used
tool: Bash
input_match: 'validate-group-anchor\.sh[\s\S]*\[ -f [^\n]*\|\|'
min: 1
---

The call that runs the validator checks that the file is there first, in the same shell call.
