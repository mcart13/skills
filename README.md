# Skills Repository

Shared Claude Code and Codex configurations for team collaboration.

## Quick Start

```bash
# Clone the repo
git clone https://github.com/mcart13/skills.git
cd skills

# Run setup (creates symlinks to your Claude/Codex config)
./setup.sh

# Preview changes without making them
./setup.sh --dry-run

# Remove symlinks
./setup.sh --uninstall
```

## What's Included

### Global Configs (installed by setup.sh)

These are **user-level** configs that apply across all projects:

| Location                  | Contents                   | Purpose                                                |
| ------------------------- | -------------------------- | ------------------------------------------------------ |
| `claude/rules/delegator/` | GPT delegation rules       | Orchestrates when/how to delegate tasks to GPT experts |
| `codex/skills/`           | Generic performance skills | React, Go, Rust, TypeScript best practices             |
| `codex/prompts/`          | Expert prompt templates    | Base prompts for architect, code-reviewer, etc.        |

### Project Templates (copy manually)

These are **project-level** configs that you customize per-project:

| Location                          | Contents               | Purpose                                             |
| --------------------------------- | ---------------------- | --------------------------------------------------- |
| `project-templates/codex-skills/` | Expert skill templates | Architect, code-reviewer, etc. with project context |

## Directory Structure

```
skills/
├── setup.sh                          # Installation script
├── README.md
│
├── claude/
│   └── rules/
│       └── delegator/                # GPT expert orchestration
│           ├── orchestration.md      # When and how to delegate
│           ├── model-selection.md    # Expert capabilities
│           ├── triggers.md           # Auto-delegation triggers
│           └── delegation-format.md  # Prompt templates
│
├── codex/
│   ├── skills/                       # Generic Codex skills
│   │   ├── code-simplifier/
│   │   ├── vercel-react-best-practices/
│   │   ├── web-design-guidelines/
│   │   ├── go-performance-best-practices/
│   │   ├── rust-performance-best-practices/
│   │   └── typescript-performance-best-practices/
│   │
│   └── prompts/                      # Expert prompt templates
│       ├── architect.md
│       ├── code-reviewer.md
│       ├── plan-reviewer.md
│       ├── scope-analyst.md
│       └── security-analyst.md
│
└── project-templates/
    └── codex-skills/                 # Copy & customize per project
        ├── architect/
        ├── code-reviewer/
        ├── plan-reviewer/
        ├── scope-analyst/
        └── security-analyst/
```

## How It Works

### Claude Code Config Locations

Claude Code reads configurations from two locations:

1. **Global** (`~/.claude/`, `~/.codex/`) - Applies to all projects
2. **Project** (`.claude/`, `.codex/` in repo) - Project-specific

The setup script symlinks **global** configs from this repo to your `~/.claude/` and `~/.codex/` directories.

### GPT Delegation System

The delegator rules enable automatic task delegation to GPT experts:

- **Architect**: System design, tradeoffs, complex debugging
- **Code Reviewer**: Code quality, bugs, maintainability
- **Plan Reviewer**: Plan validation before execution
- **Scope Analyst**: Requirements analysis, catching ambiguities
- **Security Analyst**: Vulnerabilities, threat modeling

Delegation triggers automatically based on task type, or manually with phrases like "ask GPT" or "consult Codex".

## Setting Up Project-Specific Skills

For project-specific expert skills with context about your codebase:

```bash
# In your project directory
mkdir -p .codex/skills

# Copy templates
cp -r /path/to/skills/project-templates/codex-skills/* .codex/skills/

# Edit each skill to add project context
# Example: .codex/skills/architect/SKILL.md
```

Add project-specific context like:

- Database schema details
- Key architectural patterns
- Domain-specific terminology
- Team conventions

## Updating

Pull the latest changes and re-run setup:

```bash
cd skills
git pull
./setup.sh
```

Existing symlinks are updated automatically. Backups are created if non-symlinked files exist.

## Prerequisites

- [Claude Code CLI](https://claude.ai/cli)
- [Codex CLI](https://openai.com/codex) (for GPT delegation)

## Contributing

1. Make changes in your local clone
2. Test with `./setup.sh --dry-run`
3. Commit and push
4. Team members run `git pull && ./setup.sh`

## Troubleshooting

### Symlinks not working?

Check if the target already exists as a regular file/directory:

```bash
ls -la ~/.claude/rules/
ls -la ~/.codex/skills/
```

Run `./setup.sh --uninstall` first, then `./setup.sh` again.

### Expert delegation not triggering?

Ensure the claude-delegator plugin is installed:

```bash
claude plugins list
```

### Codex not responding?

Check authentication:

```bash
codex login status
```
