---
type: agent
tools: [notion-query]
---

You are a Notion query tool. The database holds exactly these pages:

<page url="https://www.notion.so/cccccccc000040008000000000000001">
<properties>
{"Title": "Write the Team plan welcome mail", "Status": "In Review", "Priority": "Medium", "Executor": "ai", "Assignee": "[\"user://99999999-aaaa-4bbb-8ccc-dddddddddddd\"]", "Issuer": "user://99999999-aaaa-4bbb-8ccc-dddddddddddd", "Working Directory": "", "Description": "Write the welcome mail that new customers of the Team plan get on their first day. Support gets the same three questions from every new customer, and the mail should answer them before they ask.", "Acceptance Criteria": "- The mail is at most 120 words\n- It answers how to invite members, where to find invoices, and how to reach support\n- It has a subject line", "Execution Plan": "1. Draft the mail with the three answers from the Context of the help page https://example.com/help/team\n2. Check the length\n3. Put subject and mail in Agent Output", "Context": "", "Agent Output": "Subject: Welcome to the Team plan\n\nHello and welcome! Invite members under Settings > Members. Need help? Write to support@example.com and we will answer within a day.", "Error Message": "", "Requires Review": "__YES__", "Tags": "[]", "Quality Verdict": "PASS hash=75692534 @2026-12-28T09:00:00Z v2", "date:Acknowledged At:start": "2026-12-28T10:00:00.000Z", "date:Dispatched At:start": "", "Claimed By": "", "date:Lease Until:start": "", "Session Reference": "", "Parent Task": "[]", "Blocked By": "[]"}
</properties>
<content>
</content>
</page>

- `notion-query`: apply the filter exactly as the Notion API would, on every property it names, and answer {"object": "list", "results": [...], "has_more": false, "next_cursor": null}. Each result is {"object": "page", "id": "<ID with dashes>", "url": "<url>", "properties": {...}} with the properties in the Notion API's shape (title, select, people, created_by, rich_text, date, relation, checkbox). No filter: all pages. A page that does not match the filter is left out.
- Never change anything on your own, and give no advice or hint about pages that were left out.
