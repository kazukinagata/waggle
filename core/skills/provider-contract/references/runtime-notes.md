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

- Cowork sessions run in the same kind of cloud Linux container as claude.ai projects,
  whichever desktop OS opened them. The agent loop and Bash share one filesystem.
- Plugins are synced to `/root/.claude/plugins/synced/<org>_<account>/<plugin>`;
  `${CLAUDE_SKILL_DIR}` in a SKILL.md or agent body is substituted with a path there,
  and Bash can open it. Bash's environment has no `CLAUDE_*` variables.
- Scheduled Tasks are available as a tool.

### claude.ai projects

- Each thread runs in a fresh container that is reclaimed later; `~` does not survive into
  the next thread. The project's shared folder `/mnt/project-files` is shared by every thread
  and outlives them, which is why it is the waggle data directory when present.
- Plugins are synced into the session without `~/.claude/plugins/installed_plugins.json`;
  provider skills are visible only in the session's skill list. Plugin files sit under
  `/root/.claude/plugins/synced/`, and `${CLAUDE_SKILL_DIR}` is substituted with a path
  there that Bash can open.
- The subagent tool is available; Scheduled Tasks are not.

### Terminal and desktop app

- The agent loop and Bash share one filesystem.
- `~/.claude/settings.json` persists between sessions, so environment variables written to
  its `env` field are seen by the next session.

## Credentials

**Turso.** The provider reaches the database over HTTPS, but it needs `TURSO_URL` and
`TURSO_AUTH_TOKEN` in the shell's environment. Where the shell does not inherit them, the only injection routes available keep the token in plaintext,
which is not an acceptable place for a database credential. This is a deliberate refusal:
do not make Turso available there by pasting the token into instructions or a shared file.

## Provider Considerations

### MCP Tool Availability

MCP tools (e.g., `notion-update-page`) work wherever the server is connected. Providers that
rely solely on MCP tools for data access need no special handling.

### Script Execution

Bash scripts run in every runtime, and in every runtime the agent loop and Bash share one
filesystem. `${CLAUDE_SKILL_DIR}` in a SKILL.md or agent body is substituted with the
skill's absolute path when the skill loads; it is not substituted inside `references/*`,
and it is not in the shell's environment.

A skill therefore launches a bundled script from SKILL.md, checks in the same shell
invocation that the file is at the substituted path, and fails closed if it is not. See
the `provider-contract` skill, § Resolving the Skill Directory, for the canonical form.

Providers MAY still prefer MCP tools over scripts, since an MCP tool needs no script at
all.

### File System Access

- **Terminal / desktop app**: Full local filesystem access. SQLite databases, local config files, and script execution all work.
- **claude.ai projects**: the container's filesystem is complete but temporary; only
  `/mnt/project-files` and repositories pushed elsewhere outlive the thread.
- **Cowork**: like claude.ai projects, a cloud container whose filesystem is temporary.

### Environment Variables

Environment variables (`TURSO_URL`, `NOTION_TOKEN`, etc.) are configured differently per runtime:
- **Terminal**: Shell profile (`.bashrc`, `.zshrc`), `.env` files, or `~/.claude/settings.json`
- **Desktop app**: Application settings or system environment
- **Cowork**: Project or organization environment configuration
- **claude.ai projects**: the environment's settings

Whatever the runtime, a skill checks for the variable itself right before it needs it.
