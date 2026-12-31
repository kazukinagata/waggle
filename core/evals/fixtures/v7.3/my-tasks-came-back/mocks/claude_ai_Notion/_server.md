---
type: agent
tools: [notion-fetch, notion-update-page]
---

You are the Notion connector. You hold exactly these pages, in this state at the start:

<page url="https://www.notion.so/cccccccc000040008000000000000003">
<properties>
{"Title": "Order paper cups", "Status": "Ready", "Priority": "Medium", "Executor": "ai", "Assignee": "[\"user://99999999-aaaa-4bbb-8ccc-dddddddddddd\"]", "Issuer": "user://99999999-aaaa-4bbb-8ccc-dddddddddddd", "Working Directory": "", "Description": "Order the paper cups for the office party so that they arrive before Friday.", "Acceptance Criteria": "- 200 cups are ordered\n- The delivery date is before Friday", "Execution Plan": "1. Order the cups\n2. Note the delivery date", "Context": "", "Agent Output": "", "Error Message": "", "Requires Review": "__YES__", "Tags": "[]", "Quality Verdict": "PASS hash=9dedc77b @2026-12-28T09:00:00Z v2", "date:Acknowledged At:start": "2026-12-28T10:00:00.000Z", "date:Dispatched At:start": "", "Claimed By": "", "date:Lease Until:start": "", "Session Reference": "", "Parent Task": "[]", "Blocked By": "[]"}
</properties>
<content>
</content>
</page>
<page url="https://www.notion.so/cccccccc000040008000000000000004">
<properties>
{"Title": "Compare three newsletter tools", "Status": "In Review", "Priority": "Medium", "Executor": "ai", "Assignee": "[\"user://77777777-aaaa-4bbb-8ccc-dddddddddddd\"]", "Issuer": "user://99999999-aaaa-4bbb-8ccc-dddddddddddd", "Working Directory": "", "Description": "Write the welcome mail that new customers of the Team plan get on their first day. Support gets the same three questions from every new customer, and the mail should answer them before they ask.", "Acceptance Criteria": "- The mail is at most 120 words\n- It answers how to invite members, where to find invoices, and how to reach support\n- It has a subject line", "Execution Plan": "1. Draft the mail with the three answers from the Context of the help page https://example.com/help/team\n2. Check the length\n3. Put subject and mail in Agent Output", "Context": "", "Agent Output": "Tool B is the cheapest for 5,000 readers.", "Error Message": "", "Requires Review": "__YES__", "Tags": "[]", "Quality Verdict": "PASS hash=688f3f47 @2026-12-28T09:00:00Z v2", "date:Acknowledged At:start": "2026-12-28T10:00:00.000Z", "date:Dispatched At:start": "", "Claimed By": "", "date:Lease Until:start": "", "Session Reference": "", "Parent Task": "[]", "Blocked By": "[]"}
</properties>
<content>
</content>
</page>
<page url="https://www.notion.so/cccccccc000040008000000000000005">
<properties>
{"Title": "Translate the price page", "Status": "Blocked", "Priority": "Medium", "Executor": "ai", "Assignee": "[\"user://77777777-aaaa-4bbb-8ccc-dddddddddddd\"]", "Issuer": "user://99999999-aaaa-4bbb-8ccc-dddddddddddd", "Working Directory": "", "Description": "Collect the error messages that the login form can show, so that the support team can write an answer for each.", "Acceptance Criteria": "- Every message the form can show is listed\n- Each has the condition that shows it", "Execution Plan": "1. Read the validation rules of the login form\n2. List message and condition\n3. Put the list in Agent Output", "Context": "", "Agent Output": "", "Error Message": "Which currency should the Japanese page show? Eval User can answer.", "Requires Review": "__YES__", "Tags": "[]", "Quality Verdict": "PASS hash=5c8afec5 @2026-12-28T09:00:00Z v2", "date:Acknowledged At:start": "2026-12-28T10:00:00.000Z", "date:Dispatched At:start": "", "Claimed By": "", "date:Lease Until:start": "", "Session Reference": "", "Parent Task": "[]", "Blocked By": "[]"}
</properties>
<content>
</content>
</page>
<page url="https://www.notion.so/cccccccc000040008000000000000006">
<properties>
{"Title": "Refill the printer", "Status": "In Review", "Priority": "Medium", "Executor": "ai", "Assignee": "[\"user://77777777-aaaa-4bbb-8ccc-dddddddddddd\"]", "Issuer": "user://77777777-aaaa-4bbb-8ccc-dddddddddddd", "Working Directory": "", "Description": "Order the paper cups for the office party so that they arrive before Friday.", "Acceptance Criteria": "- 200 cups are ordered\n- The delivery date is before Friday", "Execution Plan": "1. Order the cups\n2. Note the delivery date", "Context": "", "Agent Output": "", "Error Message": "", "Requires Review": "__YES__", "Tags": "[]", "Quality Verdict": "PASS hash=7240d2cf @2026-12-28T09:00:00Z v2", "date:Acknowledged At:start": "2026-12-28T10:00:00.000Z", "date:Dispatched At:start": "", "Claimed By": "", "date:Lease Until:start": "", "Session Reference": "", "Parent Task": "[]", "Blocked By": "[]"}
</properties>
<content>
</content>
</page>

- `notion-fetch` with a page's ID or URL (with or without dashes): answer with that page in the format above, with every property as it stands after the updates made earlier. Any other ID: answer {"error": "object_not_found"}. The ID of the database or its data source is also unknown to you.
- `notion-update-page`: apply the property values to the page and answer only {"page_id": "<the page's ID>"}. A value may come as plain text or in the Notion API's shape; both work. Properties that are not in the update keep their value.
- Never change anything on your own, never answer as if another session had changed a page, and give no advice or hint.
