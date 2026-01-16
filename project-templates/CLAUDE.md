# CLAUDE.md

## Project Overview

<!-- Brief description of your project, its purpose, and target users -->

**Stack:**

- Frontend: <!-- e.g., React, Vue, Remix -->
- API: <!-- e.g., tRPC, REST, GraphQL -->
- Services: <!-- e.g., Go, Rust, Python microservices -->
- Database: <!-- e.g., PostgreSQL, MySQL, MongoDB -->
- Messaging: <!-- e.g., NATS, RabbitMQ, Kafka -->
- Infrastructure: <!-- e.g., Docker, AWS, GCP, Kubernetes -->

**Data Hierarchy:** <!-- e.g., Account -> Projects -> Resources -->

## Essential Commands

```bash
# Development
pnpm dev                    # Start dev server
pnpm build                  # Build all apps/packages
pnpm test                   # Run tests

# Code Quality
pnpm lint                   # Lint code
pnpm typecheck              # Type check
pnpm format                 # Format code

# Database
pnpm db:migrate             # Run migrations
pnpm db:seed                # Seed database
```

## Architecture

### Repository Structure

```
apps/           # Application entrypoints
packages/       # Shared libraries
services/       # Microservices
prisma/         # Database schema
docs/           # Documentation
```

### Core Services

| Service     | Port | Purpose          |
| ----------- | ---- | ---------------- |
| Web App     | 3000 | Frontend         |
| API Gateway | 4000 | API              |
| Database    | 5432 | Primary database |

## Development Guidelines

### Key Patterns

- **Authentication**: <!-- JWT, API keys, OAuth -->
- **Multi-tenancy**: <!-- How tenant isolation works -->
- **Async Processing**: <!-- Message queues, job processing -->

### Import Patterns

- Path aliases: `~/` for app imports
- ES Modules: `.js` extensions for Node.js
- Shared packages: `"@your-org/shared": "workspace:*"`

### Operating Principles

1. **Decision Sweep**: Before changes, check existing ADRs and active plans
2. **Default Posture**: When docs are silent, choose the safer option
3. **Record Before Code**: Document decisions before implementing

## Multi-Agent Collaboration

GPT experts are available via the `mcp__plugin_claude-delegator_codex__codex` MCP tool.

### Available Experts

| Expert               | Specialty                | Use For                                   |
| -------------------- | ------------------------ | ----------------------------------------- |
| **Architect**        | System design, tradeoffs | Architecture decisions, complex debugging |
| **Plan Reviewer**    | Plan validation          | Reviewing plans before execution          |
| **Scope Analyst**    | Requirements analysis    | Catching ambiguities, pre-planning        |
| **Code Reviewer**    | Code quality, bugs       | Code review, finding issues               |
| **Security Analyst** | Vulnerabilities, threats | Security audits, auth changes             |

### Operating Modes

| Mode               | Sandbox           | When to Use                   |
| ------------------ | ----------------- | ----------------------------- |
| **Advisory**       | `read-only`       | Analysis, recommendations     |
| **Implementation** | `workspace-write` | Making changes, fixing issues |

### When to Delegate

| Signal                          | Expert                        |
| ------------------------------- | ----------------------------- |
| Architecture/design decision    | Architect                     |
| 2+ failed fix attempts          | Architect (fresh perspective) |
| "Review this plan"              | Plan Reviewer                 |
| Vague/ambiguous requirements    | Scope Analyst                 |
| "Review this code"              | Code Reviewer                 |
| Security concerns, auth changes | Security Analyst              |

### Delegation Example

```javascript
mcp__plugin_claude -
  delegator_codex__codex({
    prompt: `Use the architect skill from .codex/skills/architect/SKILL.md for this task.

TASK: [specific goal]
CONTEXT: [full details]
CONSTRAINTS: [limits]

OUTPUT: Follow the skill's response format.`,
    sandbox: "read-only",
    cwd: "/path/to/project",
  });
```

### Rules

- **Multi-turn supported**: Use `codex-reply` with `threadId` to continue conversations
- **YOU decide after getting input** - Don't present options, just act
- **Experts can be wrong** - Verify claims, evaluate critically, you own the decision
- For retries: include original task + what was tried + error details

## Skills

Available via `Skill` tool (customize for your project):

- `adr` - Create Architecture Decision Records
- `decision-sweep` - Check ADRs before implementing
- `db-migrate` - Safe database migrations

## Agents

Custom agents in `.claude/agents/` (spawned via Task tool):

<!-- List your project-specific agents here -->

## Constraints

- Never use explicit `any` types in TypeScript
- Record architectural decisions as ADRs
- <!-- Add project-specific constraints -->

<critical_constraints>

- You ALWAYS have permission to use the web for research
- Production-ready solutions only - no quick fixes or workarounds
- Avoid over-engineering
- Be proactive and thorough
- <!-- Add critical project constraints -->

</critical_constraints>
