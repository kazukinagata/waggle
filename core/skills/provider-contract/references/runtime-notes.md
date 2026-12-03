# Runtime Notes

Waggle runs in several runtimes: a terminal (Claude Code CLI), the Claude desktop app,
Cowork, and claude.ai projects. It does **not** detect which one it is in and branch on the
answer — every choice is made by checking, right before the step, whether the tool,
variable, or place the step needs is available (see the `provider-contract` skill,
§ Choosing by Capability, Not by Environment).

This file records what is known about specific runtimes, so that a check can be written
for the right capability. Nothing here is a branch condition.

## Known Runtime Facts

### Cowork

- The agent loop runs natively on the host; code execution happens in an isolated Linux
  VM. The same plugin exists at unrelated paths in each — see § Script Execution.
- Bash in the VM does not inherit the host's `CLAUDE_*` environment variables.
- The session home is per-session and unreachable from other sessions. A connected folder
  is host-backed and survives across sessions.
- `tmux` and `jq` are present in the VM; `sqlite3` is not.
- Scheduled Tasks are available as a tool.

**On tmux specifically:** `tmux` *is* installed in Cowork's execution VM, but a pane
created inside the VM is not visible to the user. Waggle offers tmux parallelism only when
the shell itself runs inside a tmux session the user is attached to (`$TMUX` is set), so a
VM that merely has the binary never gets it.

### claude.ai projects

- Each thread runs in a fresh container that is reclaimed later; `~` does not survive into
  the next thread. The project's shared folder `/mnt/project-files` is shared by every thread
  and outlives them, which is why it is the waggle data directory when present.
- Plugins are synced into the session without `~/.claude/plugins/installed_plugins.json`;
  provider skills are visible only in the session's skill list.
- The subagent tool is available; Scheduled Tasks are not.

### Terminal and desktop app

- The agent loop and Bash share one filesystem.
- `~/.claude/settings.json` persists between sessions, so environment variables written to
  its `env` field are seen by the next session.

## Credentials

**Turso.** The provider reaches the database over HTTPS, but it needs `TURSO_URL` and
`TURSO_AUTH_TOKEN` in the shell's environment. Where the shell does not inherit them (for
example Cowork's VM), the only injection routes available keep the token in plaintext,
which is not an acceptable place for a database credential. This is a deliberate refusal:
do not make Turso available there by pasting the token into instructions or a shared file.

## Provider Considerations

### MCP Tool Availability

MCP tools (e.g., `notion-update-page`) work wherever the server is connected. Providers that
rely solely on MCP tools for data access need no special handling.

### Script Execution

Bash scripts run in every runtime, but not always in the same filesystem as
the agent loop.

- **Terminal / desktop app / claude.ai projects**: the agent loop and Bash share one filesystem. A path the
  agent has is a path the shell can open.
- **Cowork**: two privileged environments. The agent loop runs natively on the host
  (Read, Grep, Glob, Skill, MCP); code execution happens in an isolated Linux VM
  (Bash). The same plugin therefore exists at unrelated paths in each, and only the
  `plugin_<id>/skills/<name>` tail is common to them. Scripts themselves are present
  and executable in the VM — mounted read-only under
  `/sessions/<session>/mnt/.remote-plugins/`, byte-identical to the host copy — so the
  constraint is addressing, not availability.

Consequently a skill MUST resolve `${CLAUDE_SKILL_DIR}` in the shell before invoking a
bundled script, in the same shell invocation, and MUST fail closed if resolution does
not land on the expected file. See the `provider-contract` skill,
§ Resolving the Skill Directory, for the canonical resolver.

Tool availability in the Cowork VM, as measured: `tmux` and `jq` are present;
`sqlite3` is not.

Providers MAY still prefer MCP tools over scripts, since an MCP tool needs no path
resolution at all.

### File System Access

- **Terminal / desktop app**: Full local filesystem access. SQLite databases, local config files, and script execution all work.
- **claude.ai projects**: the container's filesystem is complete but temporary; only
  `/mnt/project-files` and repositories pushed elsewhere outlive the thread.
- **Cowork**: two layers, with different persistence.
  - The **session home** is created fresh per session, and another session's home is
    permission-denied. Nothing written there survives or is shared.
  - A **connected folder** is host-backed and mounted into the VM, so writes there do
    survive across sessions. Concurrent access to one connected folder from two
    sessions is untested — do not rely on it for locking.

  `sqlite3` is not installed in the VM, so the SQLite provider's capability check fails
  there. Notion works through MCP tools.

### Environment Variables

Environment variables (`TURSO_URL`, `NOTION_TOKEN`, etc.) are configured differently per runtime:
- **Terminal**: Shell profile (`.bashrc`, `.zshrc`), `.env` files, or `~/.claude/settings.json`
- **Desktop app**: Application settings or system environment
- **Cowork**: Project or organization environment configuration
- **claude.ai projects**: the environment's settings

Whatever the runtime, a skill checks for the variable itself right before it needs it.
