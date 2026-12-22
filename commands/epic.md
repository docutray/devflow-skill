---
description: "Create a DevFlow epic plan with phases, GitHub issues, and optional epic branch"
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash(git status:*)
  - Bash(gh label list:*)
  - Bash(gh issue view:*)
  - Bash(gh issue list:*)
disable-model-invocation: true
argument-hint: "<epic-name> [--priority=low|medium|high|critical] [--target-version=X.Y.Z] [--epic-branch]"
---

# DevFlow Epic Wrapper

Use the `devflow` skill as the source of truth.

1. Read `@${CLAUDE_PLUGIN_ROOT}/skills/devflow/SKILL.md`.
2. Read `@${CLAUDE_PLUGIN_ROOT}/skills/devflow/references/epic.md`.
3. Treat `$ARGUMENTS` as the epic planning request.
4. Follow the epic planning workflow exactly.
5. After creating sub-issues, follow the skill's workflow handoff and recommend the DevFlow development workflow for the first sub-issue, offering `/devflow:dev issue#<number>` as the Claude Code shortcut.
