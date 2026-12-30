{
 "object": "list",
 "results": [
  {
   "object": "page",
   "id": "dddddddd-0000-4000-8000-000000000001",
   "url": "https://www.notion.so/dddddddd000040008000000000000001",
   "created_time": "2026-11-20T00:00:00.000Z",
   "last_edited_time": "2026-12-02T09:00:00.000Z",
   "properties": {
    "Title": {
     "type": "title",
     "title": [
      {
       "plain_text": "Publish the January shipping dates"
      }
     ]
    },
    "Status": {
     "type": "select",
     "select": {
      "name": "Ready"
     }
    },
    "Priority": {
     "type": "select",
     "select": {
      "name": "High"
     }
    },
    "Executor": {
     "type": "select",
     "select": {
      "name": "ai"
     }
    },
    "Assignee": {
     "type": "people",
     "people": [
      {
       "id": "99999999-aaaa-4bbb-8ccc-dddddddddddd",
       "name": "Eval User"
      }
     ]
    },
    "Issuer": {
     "type": "created_by",
     "created_by": {
      "id": "99999999-aaaa-4bbb-8ccc-dddddddddddd",
      "name": "Eval User"
     }
    },
    "Working Directory": {
     "type": "rich_text",
     "rich_text": [
      {
       "plain_text": "/home/me/shop-site"
      }
     ]
    },
    "Description": {
     "type": "rich_text",
     "rich_text": [
      {
       "plain_text": "The shipping page at https://shop.example.com/pages/shipping still lists the December dates. Replace the table with the January dates: orders until 2027-01-15 ship on 2027-01-18, orders until 2027-01-29 ship on 2027-02-01. Only that table changes."
      }
     ]
    },
    "Acceptance Criteria": {
     "type": "rich_text",
     "rich_text": [
      {
       "plain_text": "- The live shipping page lists both January rows with exactly these dates, checked after publishing\n- No December date is left in the table\n- The text above and below the table is unchanged"
      }
     ]
    },
    "Execution Plan": {
     "type": "rich_text",
     "rich_text": [
      {
       "plain_text": "1. Open the shipping page source and replace the two rows of the table\n2. Publish the page\n3. Open the live page and check all three criteria"
      }
     ]
    },
    "Context": {
     "type": "rich_text",
     "rich_text": [
      {
       "plain_text": "The dates were agreed with the warehouse on 2026-11-25."
      }
     ]
    },
    "Agent Output": {
     "type": "rich_text",
     "rich_text": []
    },
    "Error Message": {
     "type": "rich_text",
     "rich_text": []
    },
    "Requires Review": {
     "type": "checkbox",
     "checkbox": false
    },
    "Tags": {
     "type": "multi_select",
     "multi_select": []
    },
    "Quality Verdict": {
     "type": "rich_text",
     "rich_text": [
      {
       "plain_text": "PASS hash=4acad1e0 @2026-12-01T09:00:00Z v2"
      }
     ]
    },
    "Due Date": {
     "type": "date",
     "date": null
    },
    "Acknowledged At": {
     "type": "date",
     "date": {
      "start": "2026-12-02T09:00:00.000Z"
     }
    },
    "Dispatched At": {
     "type": "date",
     "date": null
    },
    "Session Reference": {
     "type": "rich_text",
     "rich_text": []
    },
    "Claimed By": {
     "type": "rich_text",
     "rich_text": []
    },
    "Lease Until": {
     "type": "date",
     "date": null
    },
    "Blocked By": {
     "type": "relation",
     "relation": []
    },
    "Parent Task": {
     "type": "relation",
     "relation": []
    }
   }
  }
 ],
 "has_more": false,
 "next_cursor": null
}
