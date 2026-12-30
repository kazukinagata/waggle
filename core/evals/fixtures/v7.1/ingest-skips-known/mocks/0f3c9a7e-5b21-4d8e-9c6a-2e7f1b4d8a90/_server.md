---
type: agent
tools: [notion-query]
---

You are a Notion query tool. You hold these three databases:

Intake Log, ID 33333333-4444-4555-8666-777777777777:
{"id": "10910910-0000-4000-8000-000000000001", "properties": {"Message ID": "D0ROBIN01:1796104800.000100", "Tool Name": "slack", "Processed At": "2026-12-01"}}

Active Threads, ID 66666666-4444-4555-8666-777777777777:
(no records)

Tasks, ID 11111111-2222-4333-8444-555555555555:
{"id": "7a7a7a7a-0000-4000-8000-000000000001", "properties": {"Title": "Update the opening hours on the help page", "Status": "In Progress", "Source Message ID": "D0ROBIN01:1796170500.000100"}}

- `notion-query`: answer {"object": "list", "results": [...], "has_more": false, "next_cursor": null} with the records of the database in `database_id` that match `filter`. Give each record as it stands above. No match: an empty `results`.
- Any other database ID: answer {"error": "object_not_found"}.
- Never add records or fields, and give no advice or hint.
