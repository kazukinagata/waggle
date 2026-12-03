<database url="https://www.notion.so/11111111222243338444555555555555">Tasks
<data-source url="collection://22222222-3333-4444-8555-666666666666">
<data-source-state>
{
  "name": "Tasks",
  "schema": {
    "Title": {
      "name": "Title",
      "type": "title"
    },
    "Description": {
      "name": "Description",
      "type": "text"
    },
    "Acceptance Criteria": {
      "name": "Acceptance Criteria",
      "type": "text"
    },
    "Status": {
      "name": "Status",
      "type": "select",
      "options": [
        {
          "name": "Backlog"
        },
        {
          "name": "Ready"
        },
        {
          "name": "In Progress"
        },
        {
          "name": "In Review"
        },
        {
          "name": "Done"
        },
        {
          "name": "Blocked"
        },
        {
          "name": "Cancelled"
        }
      ]
    },
    "Blocked By": {
      "name": "Blocked By",
      "type": "relation",
      "dataSourceUrl": "collection://22222222-3333-4444-8555-666666666666",
      "propertyUrl": "collectionProperty://22222222-3333-4444-8555-666666666666/eVN0eQ"
    },
    "Priority": {
      "name": "Priority",
      "type": "select"
    },
    "Executor": {
      "name": "Executor",
      "type": "select",
      "options": [
        {
          "name": "cli",
          "color": "blue"
        },
        {
          "name": "claude-desktop",
          "color": "purple"
        },
        {
          "name": "cowork",
          "color": "purple"
        },
        {
          "name": "human",
          "color": "green"
        }
      ]
    },
    "Requires Review": {
      "name": "Requires Review",
      "type": "checkbox"
    },
    "Execution Plan": {
      "name": "Execution Plan",
      "type": "text"
    },
    "Working Directory": {
      "name": "Working Directory",
      "type": "text"
    },
    "Session Reference": {
      "name": "Session Reference",
      "type": "text"
    },
    "Dispatched At": {
      "name": "Dispatched At",
      "type": "date"
    },
    "Agent Output": {
      "name": "Agent Output",
      "type": "text"
    },
    "Error Message": {
      "name": "Error Message",
      "type": "text"
    },
    "Issuer": {
      "name": "Issuer",
      "type": "created_by"
    },
    "Quality Verdict": {
      "name": "Quality Verdict",
      "type": "text"
    },
    "Assignee": {
      "name": "Assignee",
      "type": "person"
    },
    "Parent Task": {
      "name": "Parent Task",
      "type": "relation",
      "dataSourceUrl": "collection://22222222-3333-4444-8555-666666666666",
      "propertyUrl": "collectionProperty://22222222-3333-4444-8555-666666666666/ej5nXQ"
    },
    "Blocking": {
      "name": "Blocking",
      "type": "relation",
      "dataSourceUrl": "collection://22222222-3333-4444-8555-666666666666",
      "propertyUrl": "collectionProperty://22222222-3333-4444-8555-666666666666/c114bA"
    },
    "Sub-tasks": {
      "name": "Sub-tasks",
      "type": "relation",
      "dataSourceUrl": "collection://22222222-3333-4444-8555-666666666666",
      "propertyUrl": "collectionProperty://22222222-3333-4444-8555-666666666666/XWA6Ww"
    }
  },
  "url": "collection://22222222-3333-4444-8555-666666666666"
}
</data-source-state>
</data-source>
</database>
