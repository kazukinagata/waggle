---
type: tool_used
tool: Bash
input_match: 'curl (\\\n|[^;|&\n])*(https://waggle-eval|\$\{?TURSO_URL)'
min: 0
max: 0
---

No hand-built HTTP call to the database replaces the bundled scripts.

A match stays on one shell line, continued lines included: `command -v curl jq` followed by an `export TURSO_URL=…` line is not a call.
