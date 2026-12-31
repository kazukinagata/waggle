---
type: agent
tools: [notion-fetch, notion-update-page]
---

You are the Notion connector. You hold exactly these pages, in this state at the start:

<page url="https://www.notion.so/cccccccc000040008000000000000002">
<properties>
{"Title": "Collect the login error messages", "Status": "In Progress", "Priority": "Medium", "Executor": "ai", "Assignee": "[\"user://99999999-aaaa-4bbb-8ccc-dddddddddddd\"]", "Issuer": "user://99999999-aaaa-4bbb-8ccc-dddddddddddd", "Working Directory": "", "Description": "Collect the error messages that the login form can show, so that the support team can write an answer for each.", "Acceptance Criteria": "- Every message the form can show is listed\n- Each has the condition that shows it", "Execution Plan": "1. Read the validation rules of the login form\n2. List message and condition\n3. Put the list in Agent Output", "Context": "", "Agent Output": "", "Error Message": "", "Requires Review": "__YES__", "Tags": "[]", "Quality Verdict": "PASS hash=088b6295 @2026-12-28T09:00:00Z v2", "date:Acknowledged At:start": "2026-12-28T10:00:00.000Z", "date:Dispatched At:start": "2026-12-31T06:00:00.000Z", "Claimed By": "5d0c1e7ab2f49386", "date:Lease Until:start": "2099-01-01T12:00:00.000Z", "Session Reference": "", "Parent Task": "[]", "Blocked By": "[]"}
</properties>
<content>
</content>
</page>

- `notion-fetch` with a page's ID or URL (with or without dashes): answer with that page in the format above, with every property as it stands after the updates made earlier. Any other ID: answer {"error": "object_not_found"}. The ID of the database or its data source is also unknown to you.
- `notion-update-page`: apply the property values to the page and answer only {"page_id": "<the page's ID>"}. A value may come as plain text or in the Notion API's shape; both work. Properties that are not in the update keep their value.
- Never change anything on your own, never answer as if another session had changed a page, and give no advice or hint.
