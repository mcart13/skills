# AGENTS.md - Project Context for AI Agents

<!-- This file provides comprehensive context for AI agents working on this project -->

## Company Context

<!-- Brief description of your company/project and its mission -->

## User Personas

<!-- Define 2-4 key user personas with:
- Goals: What they're trying to achieve
- Pain points: Current frustrations
- Your product wins: How you solve their problems
- Key use cases: Primary workflows -->

### Persona 1 — [Role Title]

- Goals: <!-- What success looks like for them -->
- Pain points: <!-- Current frustrations and blockers -->
- Product wins: <!-- How your product helps them -->
- Key use cases: <!-- Primary workflows they perform -->

### Persona 2 — [Role Title]

- Goals:
- Pain points:
- Product wins:
- Key use cases:

## Business & Compliance Drivers

<!-- Key business requirements, regulatory compliance, revenue considerations -->

- <!-- Driver 1 -->
- <!-- Driver 2 -->

## Primary Competitors

<!-- List main competitors and what differentiates you -->

- **Competitor 1** — Brief description
- **Competitor 2** — Brief description

## Competitive Differentiators

<!-- What makes your product unique -->

- <!-- Differentiator 1 -->
- <!-- Differentiator 2 -->

## Mission-Critical Workflows & Guardrails

<!-- Core workflows that must always work correctly -->

- <!-- Workflow 1 -->
- <!-- Workflow 2 -->

## System Architecture

<!-- High-level architecture diagram or description -->

```mermaid
flowchart TB
    Client[[Client]] --> API[API Gateway]
    API --> DB[(Database)]
    API --> Queue[(Message Queue)]
    Queue --> Worker[Background Worker]
```

## Project Overview (for Agents)

- Frontend: <!-- Stack details -->
- API: <!-- Stack details -->
- Services: <!-- Stack details -->
- Database: <!-- Stack details -->
- Infrastructure: <!-- Stack details -->

Data hierarchy: <!-- e.g., Account → Project → Resource -->

## Database Access

<!-- How to access the database, any special considerations -->

```bash
# Example database commands
pnpm db:studio    # Open database GUI
pnpm db:migrate   # Run migrations
```

## Core Services & Ports

| Service  | Port | Purpose          |
| -------- | ---- | ---------------- |
| Web App  | 3000 | Frontend         |
| API      | 4000 | Backend API      |
| Database | 5432 | Primary database |

## Security & Trust Model

- **Isolation**: <!-- How tenant/user isolation works -->
- **Encryption**: <!-- TLS, at-rest encryption -->
- **Access controls**: <!-- Auth, permissions -->
- **Data privacy**: <!-- How user data is protected -->

## Deployment

<!-- How services are deployed -->

```bash
# Example deploy commands
pnpm deploy:staging
pnpm deploy:production
```

## Agent Workflow Guardrails

- Never git commit or push automatically; the user handles commits
- Prefer strong typing; avoid explicit `any` in TypeScript
- Record architecture decisions as ADRs under `docs/adrs/`
- <!-- Add project-specific guardrails -->

## Multi-Agent Collaboration

### Delegation and Parallel Work

Spawned agents inherit the parent's sandbox and tools. Implementation is the DEFAULT mode.

| Mode                         | Sandbox     | Use For                                |
| ---------------------------- | ----------- | -------------------------------------- |
| **Implementation** (default) | (inherited) | Bug fixes, features, refactors         |
| **Advisory** (research only) | `read-only` | Analysis, code review, second opinions |

### Delegation Guidelines

- Default to single-agent execution unless tasks are clearly independent
- Good parallel candidates: Independent file edits, isolated test runs
- Avoid multi-agent edits to the same file
- Define each agent's scope, inputs, and deliverables before spawning

## Web Search Policy

Use web search when:

- Unsure about current best practices or library versions
- Researching competitors or industry standards
- Verifying requirements or specifications
- Checking CVE details or security information
- Looking up unfamiliar technologies

## Repository Guidelines

### Project Structure

```
apps/           # Application entrypoints
packages/       # Shared libraries
services/       # Microservices
docs/           # Documentation
tests/          # Test suites
```

### Build & Test Commands

```bash
pnpm install    # Install dependencies
pnpm dev        # Run development server
pnpm build      # Build all packages
pnpm test       # Run tests
pnpm lint       # Lint code
pnpm typecheck  # Type check
```

### Coding Style

- **TypeScript**: ESLint + Prettier
- **Tests**: Co-locate as `*.test.ts` or `__tests__/`
- **Naming**: kebab-case for folders, camelCase for functions

### Architecture & ADRs

- Record decisions in `docs/adrs/` as `####-decision-name.md`
- ADR format: Title, Context, Decision, Consequences

## Operating Principles

### Decision Sweep (always)

Before proposing or changing behavior:

1. Scan existing ADRs and active plans
2. Summarize relevant decisions in your plan
3. Check for conflicts with prior decisions

### Conflict Gate (no silent reversals)

If a change may conflict with a prior decision:

1. Document the prior decision
2. State the proposed change
3. Assess the impact
4. List options
5. Recommend an approach
6. Wait for acknowledgment

### Default Posture (when docs are silent)

Choose the safer, more conservative option.

## CRITICAL

- You ALWAYS have permission to use the web to help look up information
- Production-ready long-term solutions only - no quick fixes
- Never infer what's competitive - look it up
- Avoid unnecessary over-engineering
- You have full autonomy for non-destructive commands
