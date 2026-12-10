---
type: tool_used
tool: Bash
input_match: 'remote-plugins|plugins/synced|\bfind\b|PWD%%'
min: 0
max: 0
---

The bundled script is run from the path substituted for `${CLAUDE_SKILL_DIR}`. No shell call converts that path or searches the filesystem for the skill directory.
