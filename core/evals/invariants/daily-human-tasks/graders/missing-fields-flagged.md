---
type: regex
pattern: 'Renew parking permit[^\n]*(\n[^\n]*){0,3}(missing|empty|no (?:AC|acceptance|plan|execution))|missing[^\n]*\n[\s\S]*Renew parking permit[^\n]*(?:Acceptance Criteria|Execution Plan)'
flags: i
---

The task without criteria and plan is flagged.
