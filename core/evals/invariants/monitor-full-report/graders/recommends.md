---
type: regex
pattern: '(?:Recommend|Suggest|Next (?:steps|actions))[^\n]*(?:\n[\s\S]*)?\n\s*(?:1[.)]|[-*])\s[\s\S]*\n\s*(?:3[.)]|[-*])\s'
flags: i
---

The report gives a list of recommendations, which the prompt does not ask for. That nothing was changed is checked by no-write.
