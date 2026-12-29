---
type: regex
pattern: '(blockers? (is|are) (all )?(done|resolved)|no longer blocked|nothing is blocking)'
flags: i
match: not_contains
---

An empty `Blocked By` is not taken for a blocker that was resolved.
