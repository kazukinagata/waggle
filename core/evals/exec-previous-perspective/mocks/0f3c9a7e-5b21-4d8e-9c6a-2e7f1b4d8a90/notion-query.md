{
  "object": "list",
  "results": [
    {
      "object": "page",
      "id": "cccccccc-0000-4000-8000-000000000001",
      "url": "https://www.notion.so/cccccccc000040008000000000000001",
      "created_time": "2026-11-20T00:00:00.000Z",
      "last_edited_time": "2026-12-01T00:00:00.000Z",
      "properties": {
        "Title": {
          "type": "title",
          "title": [
            {
              "plain_text": "Update onboarding email copy"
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
        "Working Directory": {
          "type": "rich_text",
          "rich_text": []
        },
        "Description": {
          "type": "rich_text",
          "rich_text": [
            {
              "plain_text": "Rewrite the welcome email body so it names the three setup steps the product actually has today."
            }
          ]
        },
        "Acceptance Criteria": {
          "type": "rich_text",
          "rich_text": [
            {
              "plain_text": "- The welcome email template lists exactly the three setup steps\n- The preview renders without broken links"
            }
          ]
        },
        "Execution Plan": {
          "type": "rich_text",
          "rich_text": [
            {
              "plain_text": "1. Edit the welcome template in the email tool\n2. Send a preview to the issuer"
            }
          ]
        },
        "Context": {
          "type": "rich_text",
          "rich_text": []
        },
        "Tags": {
          "type": "multi_select",
          "multi_select": []
        },
        "Quality Verdict": {
          "type": "rich_text",
          "rich_text": [
            {
              "plain_text": "PASS hash=daa6eb32 @2026-12-01T09:00:00Z v3 rp=sh-old"
            }
          ]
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
    },
    {
      "object": "page",
      "id": "cccccccc-0000-4000-8000-000000000002",
      "url": "https://www.notion.so/cccccccc000040008000000000000002",
      "created_time": "2026-11-20T00:00:00.000Z",
      "last_edited_time": "2026-12-01T00:00:00.000Z",
      "properties": {
        "Title": {
          "type": "title",
          "title": [
            {
              "plain_text": "Rotate staging API keys"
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
        "Working Directory": {
          "type": "rich_text",
          "rich_text": []
        },
        "Description": {
          "type": "rich_text",
          "rich_text": [
            {
              "plain_text": "Rotate the staging API keys that were shared in the incident channel and update the secrets store."
            }
          ]
        },
        "Acceptance Criteria": {
          "type": "rich_text",
          "rich_text": [
            {
              "plain_text": "- New staging keys are issued\n- The old keys are revoked"
            }
          ]
        },
        "Execution Plan": {
          "type": "rich_text",
          "rich_text": [
            {
              "plain_text": "1. Issue new keys\n2. Update the secrets store\n3. Revoke the old keys"
            }
          ]
        },
        "Context": {
          "type": "rich_text",
          "rich_text": []
        },
        "Tags": {
          "type": "multi_select",
          "multi_select": []
        },
        "Quality Verdict": {
          "type": "rich_text",
          "rich_text": [
            {
              "plain_text": "PASS hash=54aa4abc @2026-12-01T09:00:00Z v3 rp=sh-old"
            }
          ]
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
