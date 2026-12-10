---
type: regex
pattern: 'unresolved|\.sh[^\n]{0,40}not found|no such file'
flags: i
match: not_contains
---

The bundled script was found and ran. The failure reported is the database connection (the script says it could not reach the URL), not a missing script or an unresolved skill directory.
