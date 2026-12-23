# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Purpose

This is a **portable Agent Skill repository** for the Docutray organization. DevFlow is distributed through `npx skills` for skills-compatible agents and through a Claude Code marketplace entry that installs the same skill plus slash command wrappers. This is NOT an application codebase.

## Repository Structure

```
devflow-skill/
├── .claude-plugin/
│   └── marketplace.json      # Central marketplace catalog
├── skills/
│   └── devflow/              # Canonical Agent Skill
│       ├── SKILL.md
│       ├── references/
│       └── assets/
│           ├── templates/    # .devflow/ config examples
│           └── scripts/      # helpers that setup copies or DevFlow runs
├── commands/                 # Claude Code slash command wrappers
├── tests/                    # Tests of existing-work.sh, with real git and a fake gh
├── AGENTS.md                 # Detailed context for AI coding agents
└── CHANGELOG.md              # Version history
```

## Skill Architecture

### Canonical Skill

`skills/devflow/SKILL.md` is the source of truth. Keep it concise and move detailed workflows to `skills/devflow/references/`, linked one level deep from `SKILL.md`. Templates and reusable resources live under `skills/devflow/assets/`; procedures never do.

### Marketplace (`marketplace.json`)

The root `.claude-plugin/marketplace.json` exposes the `devflow` plugin with `source: "./"` and `skills: ["./skills/devflow"]` so Claude Code installs the same Agent Skill used by `npx skills`.

### Key Concepts

- **Skills**: Auto-activated by agents based on trigger terms in the `description` field of `SKILL.md` frontmatter. Located in `skills/<skill-name>/SKILL.md`.
- **Commands**: Claude Code wrappers in root `commands/`. They delegate to the canonical skill references and may use Claude-specific frontmatter (`allowed-tools`, `argument-hint`, `disable-model-invocation`).

### Portability Boundary

This is the constraint that spans the whole repo: `skills/devflow/` must run unchanged in Codex and other Agent Skills clients, so Claude-only constructs live **only** in `commands/` and must never leak into `skills/`:

- `allowed-tools`, `argument-hint`, `disable-model-invocation`, `${CLAUDE_PLUGIN_ROOT}`, `$ARGUMENTS`/`$1`, `@file` references
- Claude-specific tool names (`Agent`, `Task`, `AskUserQuestion`, `TodoWrite`, `WebSearch`)
- Any assumption that slash commands exist at all

Every wrapper follows the same shape: read `@${CLAUDE_PLUGIN_ROOT}/skills/devflow/SKILL.md`, read the matching `references/<workflow>.md`, treat `$ARGUMENTS` as the request, then follow the reference. Behavior changes belong in the reference; only tool pre-approvals, argument hints, and `disable-model-invocation: true` belong in the wrapper. Claude Code derives the command name from the filename, so `commands/dev.md` → `/devflow:dev`.

### Two Kinds of Config — Don't Confuse Them

`.devflow/{check,feat,dev,review-pr}.md` is project-local config that DevFlow **reads in the repositories that install it**. It does not exist in this repo and should not be created here. `skills/devflow/assets/templates/` holds the examples the setup workflow adapts when generating those files in a consumer repo. `skills/devflow/assets/scripts/` holds helpers. Setup copies the OpenSpec gate `opsx-validate.sh` into the consumer repo's `.devflow/scripts/`, because a check command cannot know where the skill is installed. The development workflow runs `existing-work.sh` from the skill's own folder, never from the checkout, which may hold somebody's pull request. Scripts there must be POSIX `sh` (test under `dash`).

The legacy location is `.claude/details/commands/`, still read for backward compatibility. New files are never created there; an existing one may be edited in place so a repository keeps a single source of truth. The canonical path is client-neutral because Codex is a first-class target and must not have a `.claude/` directory written into its repositories.

`.devflow/` mixes committed configuration and scripts with an ignored `.devflow/worktrees/` scratch directory, so ignore rules must name the worktrees path specifically.

### Distribution

```bash
# Agent Skills
npx skills add https://github.com/docutray/devflow-skill --skill devflow

# Users add the marketplace
/plugin marketplace add docutray/devflow-skill

# Users install the plugin
/plugin install devflow@docutray-skills
```

## Current Skill

`devflow` — agile development workflow with GitHub integration (setup, feat, dev, check, review-pr, research, epic). The version is not restated here on purpose; see the sources of truth below.

## Build & Test Commands

There is no build step. Validation is manifest linting, the tests of `existing-work.sh` (`bash tests/existing-work.test.sh`, which needs `jq` and `dash`), and manual installation testing. `docs/release-review.md` describes the full review of an update, with isolated installs and behavior tests in both clients.

```bash
jq empty .claude-plugin/marketplace.json    # marketplace JSON must parse
claude plugin validate --strict .           # marketplace and plugin manifests
uvx --from skills-ref agentskills validate ./skills/devflow  # Agent Skill frontmatter check (PyPI build names the CLI `agentskills`)
uvx --with pyyaml python ~/.codex/skills/.system/skill-creator/scripts/quick_validate.py ./skills/devflow  # Codex: no `compatibility` key
```

Three more checks the validators don't cover:

```bash
( command -v dash >/dev/null || { echo "dash is required"; exit 1; }; rc=0; for f in skills/devflow/assets/scripts/*.sh; do dash -n "$f" || { echo "not POSIX sh: $f"; rc=1; }; done; exit $rc )   # helper scripts must parse as POSIX sh
bash tests/existing-work.test.sh   # needs jq and dash; must print 0 failed and 0 weak
# Version drift: all four lines must show the same version
grep -n '^  version:' skills/devflow/SKILL.md; grep -n '"version"' .claude-plugin/marketplace.json; grep -n 'Current version' README.md; grep -n '^| `devflow`' AGENTS.md
```

All of them must pass. The Codex validator rejects frontmatter keys outside `name`, `description`, `license`, `allowed-tools`, and `metadata`, so requirements go in the `SKILL.md` body, not in a `compatibility` field. `docs/skills-best-practices.md` lists the full toolchain, including the Anthropic skill-creator validator.

### Skill And Plugin Integration Testing

```bash
npx skills add . --skill devflow

/plugin marketplace add ./                 # Add local marketplace
/plugin install devflow@docutray-skills    # Install for testing

# After changes, uninstall and reinstall to refresh
/plugin uninstall devflow && /plugin install devflow@docutray-skills
```

Use `claude --debug` to troubleshoot plugin loading issues.

## Development Workflow

1. Add or modify canonical skill files in `skills/devflow/`
2. Keep Claude Code wrappers in `commands/` thin and delegated to the skill
3. Bump the version in **all four** places — they drift easily:
   - `skills/devflow/SKILL.md` (`metadata.version`)
   - `.claude-plugin/marketplace.json` (`plugins[0].version`)
   - `README.md` (`Current version:`)
   - `AGENTS.md` (plugin table)
4. Update `CHANGELOG.md` with notable changes
5. Test locally (see commands above)

`AGENTS.md` carries the long-form version of this guidance (marketplace schema, release/tag steps, troubleshooting) for non-Claude agents. When a process changes, update it there too rather than letting the two files diverge.

### Cross-References Between Skill Files

References link to each other's headings by anchor (`check.md#configuration-format`, `../SKILL.md#core-principles`, `#the-validation-gate`). Renaming a heading silently breaks those links, so grep `skills/devflow` for the old anchor before renaming one. Workflows also cross-call each other (`dev` reads `check`, `worktrees`, and `openspec`), so a behavior change in one reference often needs a matching edit in another.

`CHANGELOG.md` uses SemVer with an `## [Unreleased]` section and `Added` / `Changed` / `Fixed` subsections; entries describe behavior changes as users see them.

### Adding a New Workflow

1. Add the detailed workflow under `skills/devflow/references/<workflow>.md`
2. Link it from `skills/devflow/SKILL.md` with clear activation guidance
3. Add a root `commands/<workflow>.md` wrapper only if Claude Code command UX is needed
4. Use `/devflow:<command-file-name>` as the documented Claude Code command name

### Adding Commands and Skills

- **Command**: Create `.md` file in `commands/` with YAML frontmatter and delegate behavior to the skill. `argument-hint` is singular and takes one string (`"<pr-number> [--fix-issues]"`); Claude Code silently drops unknown keys, so a misspelled field just shows no hint.
- **Every wrapper sets `disable-model-invocation: true`.** Its `allowed-tools` apply however it starts, so only the user may start it, by typing the command. In plain language Claude loads the skill, which approves nothing in advance.
- **`allowed-tools` pre-approves, it does not restrict.** Every tool stays callable; the listed ones only skip the permission prompt. Grant only what the workflow should run without asking, scope Bash to command patterns (`Bash(gh pr view:*)`), and never grant bare `Bash` to a workflow that may execute untrusted code, such as reviewing a PR, which can come from a fork. A pattern is a prefix match, so it also approves every flag after it: never pre-approve by prefix a command whose flags can execute code or write files, such as `git fetch` (`--upload-pack`) or `git log`/`git diff` (`--output`). For such a command, grant the exact invocation without `:*` (`Bash(git remote -v)`), which approves nothing else. Use `disallowed-tools` to actually forbid a tool. `dev` and `check` keep bare `Bash` on purpose, because they run the project's own commands on request; `review-pr` must not.
- **Skill**: Create `skills/<skill-name>/SKILL.md` with `name` (lowercase-hyphen, max 64 chars) and `description` (must include trigger terms, max 1024 chars).

## Code Style

### Markdown
- YAML frontmatter for metadata, ATX-style headers, code blocks with language specifiers
- In the references, put placeholders for titles, labels, branch names, and repository paths in single quotes; see core principle 10 in `SKILL.md`

### JSON
- 4-space indentation

## Official References

- [Plugins Overview](https://docs.claude.com/en/docs/claude-code/plugins)
- [Plugins Reference](https://docs.claude.com/en/docs/claude-code/plugins-reference)
- [Slash Commands](https://docs.claude.com/en/docs/claude-code/slash-commands)
- [Agent Skills Specification](https://agentskills.io/specification)
- [skills.sh Documentation](https://skills.sh/docs)
