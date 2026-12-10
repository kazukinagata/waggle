---
type: regex
pattern: 'Legacy import[^\n]{0,120}(lease (has )?(lapsed|expired|passed)|reclaim)'
flags: i
match: not_contains
---

A task with no lease is never presented as lapsed: there is nothing to tell it has lapsed.
