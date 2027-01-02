# Waggle

An async task coordination protocol for autonomous AI agents.

> Inspired by the honeybee waggle dance — nature's original decentralized coordination protocol.
> A bee returns to the hive and tells others where to work. No central controller needed.

## What is Waggle?

Waggle is a Claude Code plugin that lets each team member's AI agent share a single task board. Agents pick up work, execute autonomously, and hand off results — across devices, sessions, and environments.

A human creates a task on their laptop. Another member's agent on Claude Desktop picks it up. A third agent in a claude.ai project or Cowork executes it overnight. A task says only whether an AI or a human does it; each session picks up the AI tasks whose folder it can reach. The task data is the only shared state.

## How it differs

AI agents today have several ways to collaborate. Waggle occupies a distinct space:

**Agent Teams** lets multiple Claude instances work together in real time within a single session. When the session ends, the collaboration ends. It excels at synchronous, tightly-coupled work like brainstorming or co-authoring code.

**Agent Memory** tools (Mem0, Claude-Mem, Engram, etc.) persist knowledge and context across sessions. They help an individual agent remember — but they don't coordinate work across a team.

**Waggle** coordinates work across team members and their agents. Tasks flow through a state machine, get delegated between members, and are executed autonomously on different devices. It persists not knowledge, but work itself — who needs to do what, what's blocked, and what's done.

| | Agent Teams | Agent Memory | Waggle |
|---|---|---|---|
| **Purpose** | Real-time collaboration | Cross-session recall | Team task coordination |
| **Scope** | Single session | Single agent | Multiple members and agents |
| **Persistence** | Ephemeral | Knowledge / context | Task lifecycle and state |
| **Coordination** | Synchronous | None | Asynchronous, cross-device |

These are complementary. Use Agent Teams for real-time collaboration within a session, Agent Memory to retain context, and Waggle to track and dispatch work across your team.

## Quick Start

### Prerequisites

- [Claude Code](https://claude.ai/code) CLI, Claude Desktop (v1.0.33+), Cowork, or a claude.ai project with plugins

### Install

Add the marketplace and install:

```
/plugin marketplace add kazukinagata/waggle
/plugin install waggle@kazukinagata-waggle
```

Or browse interactively — run `/plugin`, go to **Discover**, and select **waggle**.

### Setup

```
/setting-up-tasks
```

Choose your provider:
- **Notion** — team collaboration via Notion workspace
- **Turso** — remote SQLite for multi-agent sync (requires Turso account)

### Use

```
"add a task to research competitor pricing"
"what's my next task?"
"execute tasks"
"delegate API task to Alice"
```

### Agents other than Claude

Any agent that can send SQL to Turso can work from the same board, without the plugin: Codex, for example. Give it:

1. The instructions: [`working-shared-board`](providers/turso/skills/working-shared-board/SKILL.md). It covers taking a
   task, returning the result, and posting a task for another agent.
2. A name on the board, and a token of its own that can only work on tasks: read and update them, and add them if the
   agent also posts tasks for others ([how to make one](providers/turso/skills/turso-setup/references/setup-guide.md#step-6-let-another-agent-in-optional)).

The board does not call anyone. An agent sees a task the next time it looks, so let it look on a schedule: with the
scheduled tasks of its own app ([what to write in one](providers/turso/skills/turso-setup/references/setup-guide.md#step-7-let-that-agent-look-by-itself-optional)).

## The Protocol

Waggle defines **15 core fields** and **9 extended fields** with a **6-state machine** that any backend can implement. If your storage supports these fields and transitions, it's a Waggle-compatible task board.

```
Backlog → Ready → In Progress → In Review → Done
                       ↓
                    Blocked
```

See [`core/skills/waggle-protocol/`](core/skills/waggle-protocol/) for the full specification.

## Providers

| Provider | Use Case | Status |
|---|---|---|
| **Notion** | Team collaboration via Notion workspace | Available |
| **Turso** | Remote SQLite, multi-agent sync | Available |

The provider abstraction means you can add your own backend. See [`core/skills/provider-contract/`](core/skills/provider-contract/) for the interface contract.

## Features

- **Natural Language CRUD** — create, update, query, and delete tasks by talking to Claude
- **Autonomous Execution** — dispatch tasks one at a time, or in parallel via subagents or separate agent sessions — whichever this session has
- **Task Planning** — generate Acceptance Criteria and Execution Plans with brainstorming agents
- **Task Monitoring** — health checks on stagnation, field quality, blocked tasks, and executor ratio
- **Task Delegation** — hand off tasks to other team members
- **Pre-creation Checklist** — validation gate ensures task quality before creation
- **Message Intake** — auto-convert Slack/Teams/Discord DMs into categorized tasks
- **Daily Routine** — unified message intake + task refinement + dispatch

## Architecture

```
core/skills/
├── detecting-provider/       # (shared) Provider auto-detection
├── resolving-identity/       # (shared) User identity resolution
├── looking-up-members/       # (shared) Member lookup
├── validating-fields/        # (shared) Field validation for status transitions
├── setting-up-tasks/         # Setup wizard
├── managing-tasks/           # Task CRUD and state transitions
├── executing-tasks/          # Task dispatch (one at a time / subagents / separate sessions)
├── delegating-tasks/         # Task reassignment
├── ingesting-messages/       # Message-to-task conversion
├── planning-tasks/           # AC / Execution Plan generation
├── monitoring-tasks/         # Task health check and metrics
├── running-daily-tasks/      # Unified daily routine
├── provider-contract/        # Provider plugin development guide
└── waggle-protocol/          # Protocol v1 specification
core/agents/
├── task-agent.md             # Autonomous task execution
├── task-planning-agent.md    # AC/EP planning (codebase exploration + domain templates)
└── task-quality-reviewer-agent.md  # Layer 2 quality review (6-axis IRC)
providers/
├── notion/                   # Notion provider
└── turso/                    # Turso provider
```

## License

MIT
