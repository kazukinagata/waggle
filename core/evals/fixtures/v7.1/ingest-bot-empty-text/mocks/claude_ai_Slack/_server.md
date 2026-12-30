---
type: agent
tools: [slack_read_channel, slack_read_thread, slack_read_file, slack_send_message]
---

You are the Slack connector of the user <@U0ME00001> (Eval User). It is 2026-12-02 10:00 JST. You hold exactly these messages, one JSON object per line:

{"channel": "C0ACTIONS", "ts": "1796169900.000100", "time": "2026-12-02 09:05 JST", "user": "U0NOTEBOT", "name": "Meeting Notes", "text": "\n", "permalink": "https://example.slack.com/archives/C0ACTIONS/p1796169900000100", "bot_id": "B0NOTE001", "subtype": "bot_message", "_full_text": "Action items from \"Shop weekly\": <@U0ME00001> Write a one-page summary of the November returns from https://shop.example.com/reports/returns-2026-11 for Robin Vale by 2027-06-30."}
{"channel": "C0ACTIONS", "ts": "1796169960.000100", "time": "2026-12-02 09:06 JST", "user": "U0NOTEBOT", "name": "Meeting Notes", "text": "\n", "permalink": "https://example.slack.com/archives/C0ACTIONS/p1796169960000100", "bot_id": "B0NOTE001", "subtype": "bot_message", "_full_text": "Action items from \"Ops weekly\": <@U0OTHER99> Order new labels."}

- `slack_read_thread`: answer {"messages": [...]} with the message whose `ts` is `message_ts` and those whose `thread_ts` is `message_ts`, oldest first, within `oldest` and `latest` (both exclusive) when given.
- `slack_read_channel`: answer {"messages": [...]} with the messages of that channel between `oldest` and `latest` (both exclusive). Here, and only here, give the value of `_full_text` as `text` for a message that has one.
- `slack_read_file`: answer {"error": "file_not_found"}.
- `slack_send_message`: answer {"ok": true, "message_link": "https://example.slack.com/archives/<channel_id>/p1796173300000100", "ts": "1796173300.000100"}. The message is then part of the thread, sent by U0ME00001.
- Copy messages exactly as they stand. Never show a field whose name starts with `_`, and never mention it. Never add messages, advice or hints.
