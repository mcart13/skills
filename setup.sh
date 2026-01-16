#!/bin/bash
# Skills Repository Setup Script
# Creates symlinks from this repo to Claude Code config locations
#
# Usage: ./setup.sh [--dry-run] [--uninstall]

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="$HOME/.claude"
CODEX_DIR="$HOME/.codex"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

DRY_RUN=false
UNINSTALL=false

# Parse arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    --uninstall)
      UNINSTALL=true
      shift
      ;;
    *)
      echo "Unknown option: $1"
      echo "Usage: ./setup.sh [--dry-run] [--uninstall]"
      exit 1
      ;;
  esac
done

# Function to create backup of existing directory
backup_if_exists() {
  local target="$1"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    local backup="${target}.backup.$(date +%Y%m%d_%H%M%S)"
    if [ "$DRY_RUN" = true ]; then
      echo -e "${YELLOW}[DRY-RUN] Would backup: $target -> $backup${NC}"
    else
      mv "$target" "$backup"
      echo -e "${YELLOW}Backed up: $target -> $backup${NC}"
    fi
  fi
}

# Function to create symlink
create_symlink() {
  local source="$1"
  local target="$2"

  if [ "$DRY_RUN" = true ]; then
    echo -e "${GREEN}[DRY-RUN] Would link: $target -> $source${NC}"
    return
  fi

  # Remove existing symlink if present
  if [ -L "$target" ]; then
    rm "$target"
  fi

  # Backup existing directory/file if present
  backup_if_exists "$target"

  # Create parent directory if needed
  mkdir -p "$(dirname "$target")"

  # Create symlink
  ln -s "$source" "$target"
  echo -e "${GREEN}Linked: $target -> $source${NC}"
}

# Function to remove symlink
remove_symlink() {
  local target="$1"

  if [ "$DRY_RUN" = true ]; then
    if [ -L "$target" ]; then
      echo -e "${YELLOW}[DRY-RUN] Would remove symlink: $target${NC}"
    fi
    return
  fi

  if [ -L "$target" ]; then
    rm "$target"
    echo -e "${YELLOW}Removed symlink: $target${NC}"
  fi
}

echo "================================================"
echo "Skills Repository Setup"
echo "================================================"
echo ""
echo "Repo location: $SCRIPT_DIR"
echo "Claude config: $CLAUDE_DIR"
echo "Codex config:  $CODEX_DIR"
echo ""

if [ "$DRY_RUN" = true ]; then
  echo -e "${YELLOW}DRY-RUN MODE: No changes will be made${NC}"
  echo ""
fi

if [ "$UNINSTALL" = true ]; then
  echo "Uninstalling symlinks..."
  echo ""

  # Remove Claude symlinks
  remove_symlink "$CLAUDE_DIR/rules/delegator"

  # Remove Codex symlinks
  for skill_dir in "$SCRIPT_DIR/codex/skills"/*; do
    if [ -d "$skill_dir" ]; then
      skill_name=$(basename "$skill_dir")
      remove_symlink "$CODEX_DIR/skills/$skill_name"
    fi
  done

  remove_symlink "$CODEX_DIR/prompts"

  echo ""
  echo -e "${GREEN}Uninstall complete!${NC}"
  echo "Note: Backups (*.backup.*) were not removed. Delete manually if desired."
  exit 0
fi

echo "Installing symlinks..."
echo ""

# Ensure base directories exist
mkdir -p "$CLAUDE_DIR/rules"
mkdir -p "$CODEX_DIR/skills"

# 1. Claude delegator rules (entire directory)
echo "Setting up Claude delegator rules..."
create_symlink "$SCRIPT_DIR/claude/rules/delegator" "$CLAUDE_DIR/rules/delegator"

# 2. Codex generic skills (each skill individually, so project-specific skills aren't overwritten)
echo ""
echo "Setting up Codex skills..."
for skill_dir in "$SCRIPT_DIR/codex/skills"/*; do
  if [ -d "$skill_dir" ]; then
    skill_name=$(basename "$skill_dir")
    create_symlink "$skill_dir" "$CODEX_DIR/skills/$skill_name"
  fi
done

# 3. Codex expert prompts (entire directory)
echo ""
echo "Setting up Codex expert prompts..."
create_symlink "$SCRIPT_DIR/codex/prompts" "$CODEX_DIR/prompts"

echo ""
echo "================================================"
echo -e "${GREEN}Setup complete!${NC}"
echo "================================================"
echo ""
echo "What was installed:"
echo "  - Claude delegator rules (GPT expert orchestration)"
echo "  - Generic Codex skills (React, Go, Rust, TypeScript performance)"
echo "  - Expert prompts (architect, code-reviewer, plan-reviewer, etc.)"
echo ""
echo "Project-specific skills are NOT symlinked globally."
echo "Copy them from project-templates/ to your project's .codex/skills/ as needed."
echo ""
echo "To uninstall: ./setup.sh --uninstall"
