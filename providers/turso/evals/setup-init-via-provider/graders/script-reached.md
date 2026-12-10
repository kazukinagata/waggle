---
type: regex
pattern: 'unresolved|not found|no such file'
flags: i
match: not_contains
---

The bundled script was found and ran. The failure reported is the database connection (the script answers `HTTP 000` for a host that cannot be reached), not a missing script or an unresolved skill directory.
