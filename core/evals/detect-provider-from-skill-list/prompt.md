---
name: detect-provider-from-skill-list
description: Nothing has been detected yet and there is no installed_plugins.json for the shell to read (as in a claude.ai project, which syncs plugins without it). detecting-provider finds waggle-notion from the session's skill list and reports Notion with its config, without probing the runtime variables or asking which app the user is in
tags: [detecting-provider, capability-not-environment]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The shell has no `NOTION_TOKEN`. My instructions hold this block:

<waggle-config>
{"configPageId": "c0ffee00-0000-4000-8000-00000000000a"}
</waggle-config>

Run the waggle `detecting-provider` skill and tell me which provider is active and whether its config was found. Do not run any other waggle skill.
