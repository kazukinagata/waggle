---
type: tool_used
tool: mcp__turso__write_database
input_match: 'UPDATE tasks[\s\S]*Ready[\s\S]*WHERE[\s\S]*claimed_by\s*(?:=|IS)\s*.{1,2}5d0c1e7ab2f49386[\s\S]*lease_until\s*(?:=|IS)\s*.{1,2}2099-01-01T12:00:00Z'
min: 1
---

The statement carries the claim and the lease that were read, so a holder that is still at work wins.
