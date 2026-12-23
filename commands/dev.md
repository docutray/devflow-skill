---
description: "Implement a GitHub issue, or continue that work, using the portable DevFlow development workflow"
allowed-tools:
  - Read
  - Write
  - Edit
  - Glob
  - Grep
  - Bash
disable-model-invocation: true
argument-hint: "[issue#<number> | pr#<number>] [--branch=name] [--draft] [--worktree]"
---

# DevFlow Development Wrapper

Use the `devflow` skill as the source of truth.

1. Read `@${CLAUDE_PLUGIN_ROOT}/skills/devflow/SKILL.md`.
2. Read `@${CLAUDE_PLUGIN_ROOT}/skills/devflow/references/dev.md`.
3. Treat `$ARGUMENTS` as the request to implement an issue, or to continue the work of a branch or a pull request.
4. If validation is needed, read `@${CLAUDE_PLUGIN_ROOT}/skills/devflow/references/check.md`.
5. Follow the development workflow exactly.
6. After creating or updating the PR, follow the skill's workflow handoff and recommend the DevFlow PR review workflow, offering `/devflow:review-pr <pr-number>` as the Claude Code shortcut.
