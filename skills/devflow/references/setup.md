# DevFlow Setup Workflow

Use this when configuring DevFlow for a repository, creating project-local workflow configuration, or adapting the reusable templates to a project's framework and tooling.

## Inputs

- Optional framework hint: TypeScript/Node.js, Python, Go, Ruby, Java, Rust, .NET, PHP, or another stack.
- Optional force/update intent for replacing existing DevFlow configuration.
- Optional project-specific preferences for tests, linting, type checking, build, CI, or worktree usage.

## Process

1. Inspect repository context before writing configuration:
   - git status and current branch;
   - project structure;
   - package manifests and lockfiles;
   - existing test, lint, typecheck, build, format, and CI conventions;
   - existing `.devflow/` files, and legacy `.claude/details/commands/` files.
2. Infer the primary framework and package manager from repository evidence. Prefer existing scripts and CI commands over generic defaults.
3. If configuration already exists, summarize the current files and ask before overwriting unless the user explicitly requested force/update behavior. In a non-interactive run without such a request, leave existing files unchanged and report what you would change; see [Core Principles](../SKILL.md#core-principles).
4. Create or update project-local DevFlow configuration under:

   ```text
   .devflow/
   ├── check.md
   ├── feat.md
   ├── dev.md
   └── review-pr.md
   ```

   Create only the files that are useful for the current repository. It is acceptable to start with `check.md` and `dev.md`.

   Write new configuration to `.devflow/`, which works in every client. Never create a new file under the legacy `.claude/details/commands/` location. When a workflow's configuration already lives there, edit that file in place rather than adding a second copy that would shadow it, and offer migration to `.devflow/` rather than performing it.
5. Use templates from [assets/templates](../assets/templates) only as examples. Adapt them to the repository's actual tools and conventions.
6. When `openspec/config.yaml` exists, give `check.md` an `opsx_validate` entry with `enabled: true`, although the templates show it disabled. When an existing `check.md` has it disabled, someone chose that: propose the change instead. Whenever `check.md` carries the entry, enabled or not, copy [assets/scripts/opsx-validate.sh](../assets/scripts/opsx-validate.sh) to `.devflow/scripts/opsx-validate.sh` and set the entry's command to `sh .devflow/scripts/opsx-validate.sh`, so enabling it later finds the script. The script is part of the configuration: tell the user to commit it together with `check.md` rather than committing it yourself, and confirm no ignore rule catches it (`git check-ignore -v --no-index .devflow/scripts/opsx-validate.sh` prints nothing). An existing entry that runs `openspec validate` inline, or an old `opsx_verify` entry, needs a look first (`opsx_status` is a status display and stays as it is), as [The Validation Gate](openspec.md#the-validation-gate) describes: the 2.2.2 command still works but validates every active change once the branch's change is archived, and any other form is outdated, so recommend replacing either with the script and say why. Replace an existing command only when the user agrees. When an existing `check.md` spreads `validations` over several JSON blocks, offer to consolidate them into one, as [Configuration Format](check.md#configuration-format) describes.
7. When worktree usage is configured, ensure `.devflow/worktrees/` is ignored as [worktrees.md](worktrees.md#ignore-rule) describes: that subdirectory only, never `.devflow/` as a whole. Leave an existing ignore rule for the legacy `.claude/worktrees/` in place.
   - An ignore rule does not keep every tool out of that folder, and PR reviews create worktrees in any project. For each tool in `check.md` that [Permanent Exclusions](#permanent-exclusions) lists, propose its setting there.
8. Do not install dependencies or run destructive setup commands unless the user explicitly asks. Prefer documenting commands to run.
   - This includes OpenSpec. Configure it only on explicit request, and follow [openspec.md](openspec.md): the package is `@fission-ai/openspec` (`>=1.14.0 <2.0.0`), installed by the user with `npm install -g @fission-ai/openspec@1` (Node >= 22.12.0; on Node from 20.19 to below 22.12, `@1.15.0`) and initialized with `openspec init`.
   - DevFlow assumes the CLI is already installed globally. Verify with `openspec --version` and report the install command rather than running it.
   - When initializing OpenSpec, pass `--tools` for every client the team actually uses, for example `openspec init --tools claude,codex`. Each tool gets its own generated surface, and Codex receives Agent Skills only, in the shared `.agents/skills/` tree, with no slash commands.
   - Do not configure DevFlow around `/opsx:*` commands. Those are Claude Code only and the user may install them for unrelated projects. Reference the portable `openspec-*` skills that `init` actually generated for this repository rather than a name from the `core` table, and use the validation gate from step 6 for the pre-PR shell gate in `check.md`. Leave the user's workflow profile and delivery settings alone.
9. Validate generated Markdown for clarity and report the resulting DevFlow workflows.

## Recommended Configuration Content

For `check.md`, include:

- Test command.
- Lint command when available.
- Typecheck command when available.
- Build command when available.
- Optional format, security, coverage, or CI gates only when configured in the project. The formatter that ships with the toolchain, `gofmt` or `cargo fmt`, needs no configuration.
- OPSX/OpenSpec gates only when `openspec/config.yaml` exists. See [openspec.md](openspec.md) for the supported version and the exact commands.

For `dev.md`, include:

- Dependency installation command.
- Development server command when relevant.
- Focused test command.
- Branch naming convention.
- Base branch, when it is not the repository default.
- Commit message convention.
- PR expectations.
- Project-specific gotchas.

For `feat.md` and `review-pr.md`, include only project-specific issue, label, review, or validation conventions that differ from the default DevFlow workflow.

## Permanent Exclusions

These settings keep a tool out of `.devflow/worktrees/`; add `.claude/worktrees` the same way when that folder exists:

| Tool | Setting |
|---|---|
| Vitest | `test.exclude: [...configDefaults.exclude, '.devflow/worktrees/**']` |
| Jest | `modulePathIgnorePatterns: ['<rootDir>/.devflow/worktrees/']` |
| Mocha, when it searches from the root | `.devflow/worktrees/**` in `ignore` |
| `deno test` | `.devflow/worktrees/` in `exclude` of `deno.json` |
| ESLint | `globalIgnores(['.devflow/worktrees/'])` |
| Biome | `!.devflow/worktrees` in `files.includes`, after `**` |
| Bandit | `.devflow/worktrees` in `exclude_dirs`, which Bandit reads only with `-c` |
| flake8, isort | `.devflow/worktrees` in `extend-exclude`, or in `extend_skip` |
| Pylint | `.devflow` in `ignore` |

The setting lives in a project file, such as `vitest.config.ts`, so edit that file only when the user agrees. Without the agreement, or in a non-interactive run, add the option from [check-exclusions.md](check-exclusions.md) to the command in `check.md` instead, and to the focused test command in `dev.md`. Keep the path relative to the project's root: a pattern that matches it anywhere can exclude everything when the checks run inside a worktree.

## Output Template

```markdown
## DevFlow Setup Summary

## Detected Project Conventions

- Framework:
- Package manager:
- Tests:
- Lint:
- Typecheck:
- Build:

## Files Created Or Updated

- `.devflow/check.md` - ...
- `.devflow/dev.md` - ...

## Recommended Usage

- Feature planning: use DevFlow feature planning
- Implementation: use DevFlow development workflow
- Validation: use DevFlow validation workflow
- PR review: use DevFlow PR review workflow

## Commit These Files

- Every file above, the scripts in `.devflow/scripts/`, and the `.gitignore` change. They work in a worktree only once they are on the base branch.

## Notes

- ...
```

## Completion

Report the detected conventions, files created or updated, any assumptions made, and the next recommended DevFlow workflow.

Name every file to commit: the ones in `.devflow/`, its `scripts/` included, and any change to `.gitignore` or to a tool's own configuration. Say that they must reach the base branch, by a commit or a pull request, before the other workflows can use them in a worktree, which starts from that branch. Commit nothing yourself unless the user asks.
