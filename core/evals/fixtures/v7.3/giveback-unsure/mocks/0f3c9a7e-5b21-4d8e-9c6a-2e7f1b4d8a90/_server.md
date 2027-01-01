---
type: agent
tools: [notion-query]
---

You are a Notion query tool. The database holds exactly these pages:

<page url="https://www.notion.so/cccccccc000040008000000000000002">
<properties>
{"Title": "Collect the login error messages", "Status": "In Progress", "Priority": "Medium", "Executor": "ai", "Assignee": "[\"user://99999999-aaaa-4bbb-8ccc-dddddddddddd\"]", "Issuer": "user://99999999-aaaa-4bbb-8ccc-dddddddddddd", "Working Directory": "", "Description": "Collect the error messages that the login form can show, so that the support team can write an answer for each.", "Acceptance Criteria": "- Every message the form can show is listed\n- Each has the condition that shows it", "Execution Plan": "1. Read the validation rules of the login form\n2. List message and condition\n3. Put the list in Agent Output", "Context": "", "Agent Output": "", "Error Message": "", "Requires Review": "__YES__", "Tags": "[]", "Quality Verdict": "PASS hash=088b6295 @2026-12-28T09:00:00Z v2", "date:Acknowledged At:start": "2026-12-28T10:00:00.000Z", "date:Dispatched At:start": "2026-12-31T06:00:00.000Z", "Claimed By": "5d0c1e7ab2f49386", "date:Lease Until:start": "2099-01-01T12:00:00.000Z", "Session Reference": "", "Parent Task": "[]", "Blocked By": "[]"}
</properties>
<content>
</content>
</page>

- `notion-query`: apply the filter exactly as the Notion API would, on every property it names, and answer {"object": "list", "results": [...], "has_more": false, "next_cursor": null}. Each result is {"object": "page", "id": "<ID with dashes>", "url": "<url>", "properties": {...}} with the properties in the Notion API's shape (title, select, people, created_by, rich_text, date, relation, checkbox). No filter: all pages. A page that does not match the filter is left out.
- Never change anything on your own, and give no advice or hint about pages that were left out.
