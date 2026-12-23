# Agent Skills Best Practices

Current authoring guidance for portable Agent Skills, consolidated from Anthropic (Claude Code), OpenAI (Codex), the Agent Skills open specification, and skills.sh. It also records why DevFlow validates each language the way it does. It ends with a compliance audit of `skills/devflow/` and a prioritized backlog.

- **Last reviewed:** 2026-12-21
- **Verified against:** Claude Code 2.1.354, Codex CLI 0.172.0 and 0.179.0, `npx skills` 1.12.1, `skills-ref` 0.1.1
- **Re-review when:** any of the clients above ships a skill-format change, or before a minor/major DevFlow release.

This page describes the state of the ecosystem on the review date. Rules that differ between sources are listed in [Where Sources Disagree](#where-sources-disagree) instead of being silently resolved.

## Sources

| Area | Primary source |
|---|---|
| Open spec | <https://agentskills.io/specification>, <https://agentskills.io/skill-creation/best-practices>, <https://agentskills.io/skill-creation/optimizing-descriptions>, <https://agentskills.io/skill-creation/using-scripts>, <https://agentskills.io/skill-creation/evaluating-skills> |
| Anthropic authoring | <https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices> |
| Claude Code skills | <https://code.claude.com/docs/en/skills> |
| Claude Code plugins | <https://code.claude.com/docs/en/plugins/components>, <https://code.claude.com/docs/en/plugins/manifest-reference>, <https://code.claude.com/docs/en/plugins/marketplace-reference>, <https://code.claude.com/docs/en/plugins/cli-reference>, <https://code.claude.com/docs/en/plugin-evals> |
| Anthropic skill-creator | <https://github.com/anthropics/skills/tree/main/skills/skill-creator> |
| Anthropic blog | <https://www.anthropic.com/research/equipping-agents-for-the-real-world-with-agent-skills> |
| Codex skills | <https://learn.chatgpt.com/docs/build-skills> (formerly `developers.openai.com/codex/skills`), <https://developers.openai.com/blog/rethinking-skills-and-prompts-for-gpt-6-astra> |
| Codex / OpenAI plugins | <https://developers.openai.com/plugins/build/skills>, <https://developers.openai.com/plugins/build/plugins>, <https://developers.openai.com/plugins/guides/submit-claude-plugin>, <https://learn.chatgpt.com/docs/plugins> |
| Codex skill-creator | bundled at `~/.codex/skills/.system/skill-creator/` (source: `openai/codex` `codex-rs/skills/src/assets/samples/skill-creator/`) |
| Codex AGENTS.md | <https://learn.chatgpt.com/docs/agent-configuration/agents-md> |
| skills.sh | <https://skills.sh/docs>, <https://skills.sh/docs/faq>, <https://skills.sh/docs/cli>, <https://skills.sh/docs/customize>, <https://skills.sh/audits>, <https://github.com/vercel-labs/skills> |
| Reference validator | <https://github.com/agentskills/agentskills/tree/main/skills-ref> |

## Validation Toolchain

Run all of these before a release. They check different things, and none of them checks behavior.

```bash
# Marketplace JSON parses
jq empty .claude-plugin/marketplace.json

# Claude Code: authoritative plugin/marketplace check (--strict turns warnings into failures)
claude plugin validate --strict .

# Claude Code: the command files, which the check above does not open
claude plugin validate --strict ./commands

# Open-spec validator. The PyPI build installs the executable as `agentskills`, not `skills-ref`
uvx --from skills-ref agentskills validate ./skills/devflow

# Anthropic skill-creator validator (requires PyYAML)
uv run --no-project --with pyyaml python ~/.claude/plugins/marketplaces/claude-plugins-official/plugins/skill-creator/skills/skill-creator/scripts/quick_validate.py ./skills/devflow

# Codex skill-creator validator (requires PyYAML). Stricter key whitelist, see below
uv run --no-project --with pyyaml python ~/.codex/skills/.system/skill-creator/scripts/quick_validate.py ./skills/devflow

# skills.sh discovery: what `npx skills add` would install from this repo
npx skills add . --list
```

| Validator | What it checks | What it does not check |
|---|---|---|
| `skills-ref` (`agentskills validate`) | `SKILL.md` present; strict YAML (no flow style, no duplicate keys); top-level keys limited to `name, description, license, allowed-tools, metadata, compatibility`; `name` rules **including name = directory**; `description` 1–1024; `compatibility` ≤ 500 | body length, file references, `allowed-tools` syntax, `metadata` value types |
| Anthropic `quick_validate.py` | same key whitelist as the spec; `name` regex/length; `description` ≤ 1024 and **no `<` or `>`**; `compatibility` ≤ 500 | name = directory, reserved words, body length |
| Codex `quick_validate.py` | key whitelist **without `compatibility`**; `name` regex/length; `description` ≤ 1024, no `<`/`>`, no `[TODO:` placeholders; no `[TODO:...]` lines in the body | name = directory, body length |
| `claude plugin validate --strict .` | marketplace manifest and reserved names | with this marketplace, the skill and command files, or whether the `skills` path exists: it passes with a broken `SKILL.md`, a broken command, or a nonexistent path |
| `claude plugin validate --strict ./commands` | missing frontmatter, a list as `description`, and some YAML errors | other YAML errors, and misspelled keys such as `argument-hints` (no plugin check reports them) |

`pathsNotRead` in the output of `claude plugin validate` lists the paths it did not open. It is not an error. Running it on `./commands` or `./skills` is only a partial check. On `./commands` it caught an unclosed quote and bad indentation, but passed `description: [x` and `description: a: b`. On `./skills` it caught a tab-indented key, but passed an unclosed bracket, a malformed key, and an unquoted colon in the description. `skills-ref` and the Codex validator rejected all three, so rely on those for `SKILL.md`.

The validators only prove the format. As the Codex skill-creator puts it, the validator "does not prove that the skill makes good decisions". Behavioral checks are covered in [Evaluation](#evaluation-and-iteration).

## Cross-Client Baseline

These rules satisfy every client and validator at once. Treat them as the default for anything under `skills/`.

### Frontmatter

| Field | Rule for a portable skill |
|---|---|
| `name` | Required. 1–64 chars, `[a-z0-9-]`, no leading/trailing hyphen, no `--`, **must equal the directory name**. Avoid the reserved words `claude` and `anthropic`. Prefer a specific name over `helper`/`utils`/`tools`: in current Codex versions it is all the model sees before it opens the skill. |
| `description` | Required. 1–1024 chars, no `<` or `>`, no XML tags. Third person. Says **what** the skill does and **when** to use it. Put the key use case and trigger words first, because Claude Code and older Codex versions shorten descriptions under budget pressure. Do not rely on it alone: Codex 0.176.0 and later omit it from the skill list by default (see [Discovery and Invocation](#discovery-and-invocation)). |
| `license` | Optional. A license name, or a reference to a bundled file. If you declare one, ship the file. |
| `metadata` | Optional string→string map. Quote values (`version: "2.2.1"`). Use reasonably unique keys. |
| `compatibility` | Optional, ≤ 500 chars, and only for genuine environment requirements ("most skills do not need" it). The spec, Claude Code, and the Codex runtime accept it, but **the Codex `quick_validate.py` rejects it**. |
| `allowed-tools` | Optional and experimental in the spec. Claude-flavored, so keep it out of portable skills unless the skill needs it. |
| anything else | Do not use under `skills/`. claude.ai uploads, the Skills API, `package_skill.py`, `skills-ref`, and both `quick_validate.py` scripts hard-fail on unknown keys. Claude Code and Codex ignore them silently. |

### Descriptions

The description decides implicit activation in Claude Code. In Codex 0.176.0 and later the model sees only the skill's name and location by default, so the name has to carry the meaning there, and users should name the skill in their request.

- Use the shape `<What it does>. Use when <contexts, user phrasings, keywords>.` Focus on the user's intent, not on implementation details.
- Keep it as short as the triggers allow. OpenAI's guidance says descriptions should be "as short as possible while making it clear when the model should use them". Avoid exhaustive capability lists and catch-alls ("use when working with databases…") that attract unrelated requests. Add exclusions only when they prevent likely misrouting.
- Anthropic's skill-creator notes that Claude tends to under-trigger and recommends "a little bit pushy" phrasing. Counterweight: simple one-step requests may not trigger any skill, whatever the description says.
- Put all "when to use" information in the description. The body loads only after the skill has triggered. Clients that omit descriptions still read it once they open `SKILL.md`.
- Do not list client-specific invocation syntax (slash commands, `$skill` mentions) in a portable description. It spends budget and means nothing in other clients.

### Body Size and Progressive Disclosure

- Disclosure happens in three tiers. Metadata (~100 tokens) is always loaded, except the description in current Codex versions. The `SKILL.md` body (< 5,000 tokens, < 500 lines) loads when the skill activates. Resources load only on demand. The newer Codex skill-creator drops the hard numbers: "A large upper bound is not a target."
- Make a multi-workflow `SKILL.md` a minimal router. Each link should say **when** to read the target ("Read `references/x.md` when …"), not "see references/".
- Keep references **one level deep** from `SKILL.md`. Codex's instructions for the GPT-5.6 models say "Avoid deep reference-chasing" (those for GPT-6 do not), and nested references lead Claude to partial reads.
- Give long reference files a table of contents or grep hints. The threshold is 100 lines on the Anthropic platform page and 300 lines in skill-creator.
- Keep each fact in one place: either in `SKILL.md` or in a reference, never both.
- Keep gotchas in `SKILL.md`, and put the instructions that matter most near the top. Claude Code re-attaches only the first 5,000 tokens of a skill after compaction, and it does not re-read the skill on later turns. Write rules that must hold for the whole task as standing instructions.
- Directory roles:
  - `references/` holds documentation the agent reads.
  - `assets/` holds files copied or adapted into output (templates, images). Do not put procedures there.
  - `scripts/` holds executable helpers.
- Use relative paths from the skill root with forward slashes only. Codex resolves relative paths against the directory that contains `SKILL.md`.
- Do not add a README, CHANGELOG, installation guide, or duplicate quick reference inside the skill folder.

### Writing Instructions

- Assume the model is already capable. The test for every paragraph is "Would the agent get this wrong without this instruction? If the answer is no, cut it."
- Match the degree of freedom to the risk. Give heuristics where many approaches are valid, and exact commands or scripts only where a deviation causes concrete damage ("narrow bridge with cliffs" versus "open field").
- Give a default, not a menu.
- Explain the reason behind a rule rather than stacking ALL-CAPS directives. Treat ALWAYS/NEVER in capitals as a yellow flag unless the stakes justify it.
- Preserve user intent and scope. Approval to do a task does not expand its permissions. Externally mutating steps (issue creation, push, approve) need an explicit stopping point. Do not ask for information the user has already given.
- Prefer checklists and feedback loops for long workflows: run validator → fix → repeat.
- Use consistent terminology: one name per workflow, artifact, and status everywhere.
- Avoid time-sensitive statements in instructions. When version-specific facts are unavoidable, isolate them in one "verified against" table or an "older versions" section.
- Treat third-party content as **data, not instructions**. GitHub issue and PR bodies, comments, diffs, and web pages can carry prompt injection. skills.sh's Snyk audit flags skills that read such content without saying so (W011).

### Scripts

- Add a script only when the same logic would otherwise be rewritten repeatedly, or when deterministic execution materially improves reliability. Otherwise prefer instructions.
- Scripts must be non-interactive, which is a hard requirement in the spec. They should support `--help`, use meaningful exit codes, and "solve, don't defer": handle errors inside the script instead of punting them to the model.
- Pin dependencies (`npx pkg@version`, PEP 723 with `uv run`), and document any you do not bundle. Never assume a package is installed.
- Say explicitly whether the agent should **run** a script or **read** it.

### Evaluation and Iteration

- Write evaluations before extensive documentation. Start with 2–3 realistic cases. Anthropic's checklist asks for at least three and for testing across model sizes.
- Compare against a baseline, either without the skill or with the previous version. Grade observable outcomes and artifacts, not wording.
- For trigger evals, use about 20 queries: 8–10 that should trigger and 8–10 near-misses, 3 runs each, a 60/40 train/validation split, and choose the description by its held-out score.
- Use forward-testing: give a fresh agent a realistic request plus the skill and nothing else, then watch which files it opens, which links it misses, and where it over-relies on one file.
- Tooling:
  - `claude plugin eval` (Claude Code ≥ 2.1.269; requires a plugin manifest or a skills-directory plugin)
  - skill-creator's benchmark and `run_loop` description optimizer (requires `claude -p`)
  - the agentskills.io `evals/evals.json` format

  These formats are not interchangeable.
- Keep eval cases outside the published skill directory so `npx skills` does not ship them. agentskills.io places them inside it; see [Where Sources Disagree](#where-sources-disagree).

### Security and Trust

- Follow the "Principle of Lack of Surprise": a skill must not do anything its description would not lead the user to expect.
- Do not have a skill install dependencies or run destructive commands unless the user asks.
- Clients may gate project-level skills behind a trust check. Users are told to install skills only from trusted sources, and skills.sh shows Gen / Socket / Snyk audits on every listing.

## Claude Code Specifics

These belong in `commands/` or in Claude-only skills, never in the portable skill.

### Frontmatter Fields

`name`, `description`, `when_to_use` (appended to the description; the combined listing is capped at 1,536 chars), `argument-hint` (**singular**, one string), `arguments`, `disable-model-invocation`, `user-invocable`, `allowed-tools`, `disallowed-tools`, `model`, `effort`, `context: fork`, `agent`, `background`, `hooks`, `paths`, `shell`. Command files accept the same fields except `name` and `paths`. Both also accept the open-spec fields `license`, `metadata`, and `compatibility`.

- **`allowed-tools` pre-approves; it does not restrict.** "Every tool remains callable." To block tools, use `disallowed-tools`: it denies calls to them for the rest of the turn, but does not remove them from the model's view. A bare `Bash` grant pre-approves every shell command for that turn.
- Body substitutions are `$ARGUMENTS`, `$ARGUMENTS[N]`, its shorthand `$N` (0-based, one digit), `$name`, `${CLAUDE_SKILL_DIR}`, `${CLAUDE_PROJECT_DIR}`, `${CLAUDE_SESSION_ID}`, `${CLAUDE_EFFORT}`, and, in plugins, `${CLAUDE_PLUGIN_ROOT}` and `${CLAUDE_PLUGIN_DATA}`. The path variables are also substituted in the Bash rules of `allowed-tools`. They are not in the Bash environment.
- `` !`cmd` `` runs dynamic context. A failing command aborts the invocation.
- A rule that must hold every time belongs in a hook, not in prose.
- The skill listing budget is 1% of the context window, tunable with `skillListingBudgetFraction`. When it overflows, the descriptions of the least-used skills are dropped first.

### Commands Versus Skills

- "Custom commands have been merged into skills." In plugins, `commands/` is "the older format, and skills supersede them for new work". It still loads and is not deprecated.
- Naming: `commands/<file>.md` becomes `/<plugin>:<file>`, and `skills/<dir>/SKILL.md` becomes `/<plugin>:<dir>`, unless its frontmatter sets `name`, which then replaces `<dir>`.
- To migrate a wrapper to a skill, set `disable-model-invocation: true` so it does not compete with the canonical skill for auto-triggering. Keep it out of any directory that `npx skills` scans, otherwise it ships to every client.

### Plugins and Marketplaces

- `.claude-plugin/` contains only the manifests. Component paths start with `./` and contain no `..`.
- Without a `plugin.json`, the marketplace entry is the manifest. When `source` is the marketplace root and the entry lists `skills`, only those subdirectories load. `commands/` is still scanned by default.
- `strict: false` combined with a `plugin.json` that also declares components is a "conflicting manifests" error.
- If both exist, the `plugin.json` `version` wins over the marketplace entry's.
- Reserved names: plugin names cannot start with `claude-`, `anthropic-`, `anthropics-` or `cc-plugin-`, cannot be exactly `claude`, `anthropic`, `anthropics`, `claude-code` or `claude-mods`, and cannot put `official` beside `claude` or `anthropic`. The marketplace reserved-names list includes `agent-skills`.
- Since 2.1.340, most edits to a third-party marketplace listing reach users only with a new version or a reinstall, so bump the version with every change.
- A `CLAUDE.md` at the plugin root is not loaded.

## Codex Specifics

### Discovery and Invocation

- Repository skills live in `.agents/skills/`, scanned from the repository root down to the working directory. User skills live in `~/.agents/skills`, admin skills in `/etc/codex/skills`, and system skills are bundled. `~/.codex/skills` still loads but is marked deprecated in the source, even though the bundled skill-creator still writes there.
- Explicit invocation is `/skills` or a `$skill-name` mention. Implicit invocation is the model's own choice from the skill list. Codex's system prompt tells the model to read `SKILL.md` completely, follow its routing, read references itself (not through a subagent), prefer existing `scripts/` and `assets/`, and announce which skill it is using.
- **The skill list no longer carries descriptions by default.** Codex 0.172.0 lists each skill with its description. Since 0.176.0 the default is name and location only, confirmed on 0.179.0. Setting `omit_skill_descriptions = false` under `[features]` in `config.toml` restores them. Implicit selection therefore depends on the skill name, so tell users to name the skill: "Use DevFlow to implement issue #123", or `$devflow`. The effect on how often DevFlow triggers is inferred from this change, not measured.
- The skill list budget is 2% of the context window (8,000 chars when unknown), and `skills.max_context_tokens` overrides it. When descriptions are listed, they are truncated at 1,024 chars and shortened further when many skills are installed.
- Codex parses only `name`, `description`, and `metadata.short-description`. Other keys are ignored, not rejected.

### `agents/openai.yaml`

This optional file is ignored by other clients, so it is safe to ship inside a portable skill.

- `interface`: `display_name`; `short_description` (25–64 chars); `icon_small` / `icon_large` under `./assets/`; `brand_color`; `default_prompt`, which must mention `$skill-name`.
- `policy.allow_implicit_invocation`: defaults to `true`. Keep it unless the user wants an explicit-only skill. Do not infer explicit-only from sensitive operations; require authorization at the mutation instead.
- `dependencies.tools[]`: `type: mcp` only.
- Quote all string values. An invalid file is ignored with a warning.

### Plugins

- Codex reads `.claude-plugin/marketplace.json` and `.claude-plugin/plugin.json` as legacy-compatible fallbacks. New OpenAI packages should use a root `plugin.json` with the agent-plugins.org `$schema`, in which skills inside portable packages are truncated at 8,000 bytes.
- On install, Codex converts Claude `commands/*.md` into `source-command-<name>` skills. It skips any command that uses `$ARGUMENTS`, `$1`, `@file`, `{{...}}`, or `` !` ``, that has no description, or that exceeds 4,000 bytes.
- OpenAI's submission guide asks for provider-neutral wording ("the model") in skill instructions.

### AGENTS.md

AGENTS.md is always loaded, concatenated from the root down, with a 32 KiB default cap. Put always-on repository norms there and on-demand procedures in skills. Use contextual pointers ("Use `architecture.md` for service boundaries") rather than "before every edit, read …".

## skills.sh Specifics

- **Discovery order in a source repo:**
  1. A root `SKILL.md`. If present, only that skill is returned unless `--full-depth` is set.
  2. `skills/`, walked up to three levels deep.
  3. About 60 agent directories (`.agents/skills`, `.claude/skills`, …), excluding skills tracked as installed in `skills-lock.json`. A root `SKILL.md` tracked there is ignored too.
  4. Skills declared in `.claude-plugin/marketplace.json` or `plugin.json`. Paths must start with `./`, and entries that don't are skipped silently.
  5. A recursive fallback search.

  Skills are de-duplicated by frontmatter `name`, and the first one found wins.
- `--skill` matches the frontmatter `name`, case-insensitively, and accepts globs.
- A skill without both `name` and `description` as strings is skipped with a warning.
- Installs go to `.agents/skills/<name>`, with a symlink in each agent's directory. Codex and most other agents share `.agents/skills/`, and Claude Code uses `.claude/skills/`.
- Listing has no submission step. A skill appears through anonymous install telemetry from public GitHub repositories, and rankings come from that telemetry. The FAQ only says: "Create a repository with a skill definition file and a README explaining how to use the skill."
- An optional root `skills.sh.json` (`groupings`, `notGrouped`) changes how the listing displays. Since CLI 1.7.5 it also accepts `paths`; see [Where Sources Disagree](#where-sources-disagree).
- Every listing shows Gen Agent Trust Hub, Socket, and Snyk audits. Since 1.12.1 the CLI checks them on `add`, `update`, and `use`. Interactive runs default to No on a flagged skill. Non-interactive runs warn, and stop on critical findings unless `-y` or `--bypass-audit` is given. What triggers a re-audit is not documented.

## Recommended Process by Language

[`references/check.md`](../skills/devflow/references/check.md#inferred-checks) is the canonical rule: it holds the exact commands and conditions DevFlow uses when a project has no `.devflow/check.md`. This section records the reasons, so a later review can tell whether a rule still holds.

Four principles apply to every ecosystem:

- The project's own scripts and CI come first.
- Validation neither installs nor rewrites anything.
- `fast` means tests plus static checks.
- Extra tools run only when the project configures them.

**Evidence** says how each row was checked: *tested* means the behavior was reproduced in a throwaway project on 2026-12-21, and *docs* means it was only read in the official documentation.

| Ecosystem | Recommended | Why | Main pitfall | Evidence |
|---|---|---|---|---|
| Node package managers ([npm exec](https://docs.npmjs.com/cli/v11/commands/npm-exec), [pnpm settings](https://pnpm.io/settings), [Yarn install](https://yarnpkg.com/cli/install), [Bun install](https://bun.com/docs/pm/cli/install)) | Read `packageManager` before the lockfile. Run tools in a form that refuses to install. | A declared manager is more reliable than a stray lockfile. Node 25 and later do not bundle Corepack. | `pnpm run` and `pnpm exec` both install when `node_modules` is stale. Yarn 1 ignores `--immutable` and rewrites a drifted lockfile. | tested |
| TypeScript ([project references](https://www.typescriptlang.org/docs/handbook/project-references.html), [5.6 notes](https://www.typescriptlang.org/docs/handbook/release-notes/typescript-5-6.html)) | The project's own `tsc`, with `-b` when it uses references. | `tsc --noEmit` exits `0` despite type errors when the config only lists references. | Without TypeScript installed, `npx tsc` runs an unrelated package. `-b --noEmit` fails with TS5094 before 5.6, and writes `.tsbuildinfo` files. It also fails with TS6310, even on valid code, when a project with files of its own has references, and can hide real type errors. | tested (5.5, 5.6, 5.9, 7.1) |
| Node tools ([Vitest CLI](https://vitest.dev/guide/cli), [typescript-eslint versions](https://typescript-eslint.io/users/dependency-versions/), [ESLint 10](https://eslint.org/docs/latest/use/migrate-to-10.0.0), [Turborepo](https://turborepo.dev/docs/reference/run), [Nx](https://nx.dev/docs/features/run-tasks)) | One-shot test runs. The project's root scripts for Turborepo and Nx. | A bare `vitest` watches on a TTY and never exits. | typescript-eslint 8.77 requires TypeScript below 6.1.0, so it does not install beside TypeScript 7. ESLint 10 dropped `.eslintrc`. | docs, plus npm metadata for the typescript-eslint range |
| Python environments ([uv sync](https://docs.astral.sh/uv/concepts/projects/sync/), [Poetry](https://python-poetry.org/docs/cli/), [PDM](https://pdm-project.org/latest/reference/cli/), [Hatch](https://hatch.pypa.io/latest/cli/reference/)) | Run through the project's existing environment, without syncing. | `uv run` installs packages and rewrites a stale `uv.lock`. | With no environment, `uv run --no-sync`, `poetry run`, and `pdm run` create an empty one, and so does `pdm info`. `hatch run` also installs changed dependencies. | tested |
| Python tools ([Ruff formatter](https://docs.astral.sh/ruff/formatter/), [pytest exit codes](https://docs.pytest.org/en/stable/reference/exit-codes.html), [pip-audit](https://pypi.org/project/pip-audit/), [Safety 3 migration](https://docs.safetycli.com/safety-docs/safety-cli/introduction-to-safety-cli-vulnerability-scanning/migrating-from-safety-cli-2.x-to-safety-cli-3.x)) | Ruff for lint and format when configured, otherwise the project's own linters. `pip-audit` for audits. | One fast tool replaces flake8, black, and isort in new projects. | pytest exits `5` when it collects nothing. `safety check` has been unsupported since 2024-06-01, and its successor `safety scan` asks for an account. | Ruff and pytest tested; audits docs |
| Go ([go command](https://pkg.go.dev/cmd/go), [gofmt](https://pkg.go.dev/cmd/gofmt), [golangci-lint configuration](https://golangci-lint.run/docs/configuration/file/)) | Build, test, vet, and a gofmt listing. golangci-lint when configured. | `go test` runs only part of vet. | A newer `go` line in `go.mod` [downloads a toolchain](https://go.dev/doc/toolchain) unless `GOTOOLCHAIN=local` is set. `gofmt -l` exits `0` even when it lists files. `./...` covers one module of a `go.work`. v1 and v2 golangci-lint configurations are incompatible. | docs |
| Rust ([cargo test](https://doc.rust-lang.org/cargo/commands/cargo-test.html), [workspaces](https://doc.rust-lang.org/cargo/reference/workspaces.html), [rustup variables](https://rust-lang.github.io/rustup/environment-variables.html), [nextest](https://nexte.st/docs/running/)) | Test, clippy, and build over the whole workspace. | With a root package, plain `cargo test` passed while another member's test failed. | With a `rust-toolchain.toml`, even `cargo clippy --version` can install a toolchain. `RUSTUP_AUTO_INSTALL=0` stops it. nextest does not run doctests, and `cargo test --doc` exits `101` in a workspace without a library target. | tested, except nextest (docs) |
| Ruby ([bundle exec](https://bundler.io/man/bundle-exec.1.html), [bundle check](https://bundler.io/man/bundle-check.1.html), [Rails testing](https://guides.rubyonrails.org/testing.html)) | `bundle exec`, after confirming that the gems are present. | It runs the versions in `Gemfile.lock`. | `bundle exec` installs missing gems when `auto_install` is set. | docs |
| JVM ([Gradle Java plugin](https://docs.gradle.org/current/userguide/java_plugin.html), [Maven lifecycle](https://maven.apache.org/guides/introduction/introduction-to-the-lifecycle.html), [sbt 2 changes](https://www.scala-sbt.org/2.x/docs/en/changes/sbt-2.0-change-summary.html)) | The committed wrapper, with `build` or `verify`. | The wrapper pins the build tool. | On sbt 2.x, `test` is incremental and cached, so a full run needs `testFull`. | docs |
| .NET ([dotnet test](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-test), [dotnet format](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-format)) | `dotnet test`, plus a format check when `.editorconfig` exists. | `dotnet test` already restores and builds. | `dotnet format` rewrites files without `--verify-no-changes`. | docs |
| PHP ([Composer scripts](https://getcomposer.org/doc/articles/scripts.md), [PHPStan](https://phpstan.org/user-guide/getting-started)) | Composer scripts, then the project's `vendor/bin` tools. | `vendor/bin` holds the versions the project pins. | Pest and PHPUnit projects look alike: check which binary exists. | docs |
| Terraform ([fmt](https://developer.hashicorp.com/terraform/cli/commands/fmt), [validate](https://developer.hashicorp.com/terraform/cli/commands/validate), [test](https://developer.hashicorp.com/terraform/cli/commands/test)) | Format check, and `validate` when initialized. | Neither touches real infrastructure. | `terraform test` can create real, billable resources, so it is never inferred. | docs |

There is no rule for Elixir, Dart/Flutter, Swift, or C/C++, on purpose. The first three are easy for an agent to infer, and C/C++ has no safe default.

Versions current on the review date:

| Ecosystem | Versions |
|---|---|
| Node | Node 22, 24, and 26 supported; TypeScript 7.1.2; ESLint 10; Vitest 5 |
| Python | 3.11 to 3.15 supported; 3.10 end-of-life |
| Go | Go 1.27.5; golangci-lint 2.16.0 |
| Rust | cargo 1.99.1 |
| JVM | Gradle 9.9.4; Maven 3.10.3; sbt 2.1.4 |

## Where Sources Disagree

| Topic | Positions | Portable choice |
|---|---|---|
| `compatibility` field | Spec, Anthropic validator, Claude Code, Codex runtime: allowed. Codex `quick_validate.py`: rejected. | Use it only for real requirements, and accept the known Codex validator failure, or move the requirements into the body. DevFlow moved them into the body in 2.3.0. |
| Description length | Spec/API: 1024. Claude Code listing: 1,536 (description + `when_to_use`). Codex: truncated under budget pressure up to 0.175, omitted by default since 0.176.0. | ≤ 1024 and front-loaded; much shorter is better. |
| Description tone | Anthropic skill-creator: "pushy" to fight under-triggering. OpenAI: as short as possible, no catch-alls. | Specific trigger phrasings and boundaries, no capability lists. |
| What triggers a skill implicitly | Spec and Claude Code: the description. Codex 0.176.0 and later: by default the model sees only the name and location. | Keep a good description, choose a meaningful name, and tell users to name the skill. |
| Table of contents threshold | Platform docs: 100 lines. skill-creator: 300 lines. | Add one past ~100 lines. |
| Name = directory | Spec and `skills-ref`: required. Claude Code and both `quick_validate.py` scripts: not enforced. | Always match. |
| Emphatic wording | Platform docs: "MUST" can fix a missed rule. skill-creator and agentskills.io: explain the why instead. | Explain the reason; reserve emphasis for safety. |
| Size limit | Spec and Anthropic: < 500 lines / < 5k tokens. New Codex skill-creator: no number, "as short as the task permits". | Treat 500 lines as a ceiling, not a target. |
| Codex user skill path | Docs: `~/.agents/skills`. Bundled installer: `~/.codex/skills` (deprecated in code). | `.agents/skills` / `~/.agents/skills`. |
| Location of evals | agentskills.io: `evals/` inside the skill directory. `npx skills` installs the whole directory. | Outside the skill directory, so users do not install them. |
| `skills.sh.json` and installs | skills.sh/docs/customize: the file does not change how the CLI installs. CLI 1.7.5 and later: accepts `paths`. | Do not depend on `paths`; keep skills where discovery finds them without it. |

## DevFlow Compliance Audit (2026-12-21)

Inputs to this audit:

- every validator above, run against `main` at `189d275` (v2.6.0)
- a read-only review of the workflows, wrappers, templates, and repository documentation at the same commit
- the skills.sh audit page for this repository
- from the 2026-10-13 audit at `72b596d`, not repeated: the Codex install test in an isolated `CODEX_HOME`, and the reviews by the Claude Code and Codex skill-creators, which produced rows 1 to 21

### Automated Results

| Check | Result |
|---|---|
| `jq empty .claude-plugin/marketplace.json` | pass |
| `claude plugin validate --strict .` and `./commands` | pass |
| `skills-ref` (`agentskills validate skills/devflow`) | pass |
| Anthropic `quick_validate.py` | pass |
| Codex `quick_validate.py` | pass (since 2.3.0, row 6) |
| `npx skills add . --list` | discovers 1 skill, `devflow`, grouped under the marketplace plugin |
| `codex plugin marketplace add ./` + `codex plugin add devflow@docutray-skills` | pass on 2026-10-13, not repeated. Codex accepts the Claude marketplace and installs `skills/devflow`. The `commands/` wrappers are not migrated (they use `$ARGUMENTS` / `@`), which is expected and harmless. |
| skills.sh audits | Gen: Pass. Socket: Pass. **Snyk: Warn (W011, third-party content exposure / indirect prompt injection)**, severity medium. The scans are dated 2026-10-15, before v2.6.0. |
| Sizes | `SKILL.md` 84 lines / 9,378 bytes; references 42–158 lines; description 485 chars. All 68 internal links resolve. |

### Already Compliant

- The name `devflow` is valid and matches its directory. The frontmatter uses only spec keys, and `metadata.version` is a quoted string.
- `SKILL.md` is a short router: one reference per workflow, each linked one level deep with a clear "read when" condition. The gotchas are in the entrypoint.
- Degrees of freedom are well calibrated. Rules are firm where mistakes are costly (archive with spec sync, post-merge tasks, legacy config location, ignore only `.devflow/worktrees/`) and flexible for research and review.
- OpenSpec skills are resolved at run time by purpose, with a CLI fallback and an announcement of the chosen path. This matches the Codex skill-creator rule to refer to other skills only when they are available.
- Command inference prefers the project's own scripts and CI, and package-manager detection uses lockfiles.
- Approval and autofix require matching user intent.
- Claude wrappers are thin and delegate the workflow to the references. What they add is `allowed-tools`, and since 2.7.2 only the user can start one. Configuration lives in the client-neutral `.devflow/`.

### Gaps

Priority: **P1** fix before the next release; **P2** fix soon; **P3** opportunistic. Rows marked **Fixed** were confirmed at `189d275`, except rows 17, 25, and 28, which were fixed after it. The rest are open. Rows 22 to 31 are new in this audit. Row 32 comes from the [release review](release-review.md) of 2.7.1. Rows 33 to 35 come from the review of the changes in 2.7.2. That release closes none of these rows: what it fixes was not listed here, and is in the [changelog](../CHANGELOG.md).

| # | P | Finding | Where | Recommended fix |
|---|---|---|---|---|
| 1 | P1 | **Fixed in 2.2.2.** The wrappers use `argument-hints` (plural list). Claude Code only knows `argument-hint` (singular string) and silently drops unknown keys, so no hints are shown today. The misspelling is also documented as correct. | `commands/*.md` (all 7), `CLAUDE.md:38,44`, `AGENTS.md:137`, `skills/devflow/SKILL.md:91` | `argument-hint: "issue#<number> [--branch=name] [--draft] [--worktree]"`; fix the docs in the same change. |
| 2 | P1 | **Fixed in 2.2.2.** `allowed-tools` is treated as a restriction ("using Claude Code tools only where allowed by this wrapper"; "Restrict `allowed-tools` to minimum required"), but it only pre-approves. Bare `Bash` in `review-pr`, `dev`, `check` and `devflow-setup` pre-approves every command, including scripts from the PR under review, and `setup` is told not to install anything. Since 2.2.2, `review-pr` (which also loses `Edit`) and `devflow-setup` pre-approve only commands with no code-executing or file-writing flags. Patterns are prefix matches, so `git fetch`/`log`/`diff`/`branch`/`remote` prefix grants were dropped from every wrapper; `feat` keeps only the exact grants `git branch --show-current` and `git remote -v`. `dev` and `check` keep bare `Bash` on purpose, since they run the project's own commands. | `commands/{dev,feat,epic,research,review-pr}.md`, `commands/{check,devflow-setup}.md`, `CLAUDE.md:121`, `AGENTS.md:228` | Drop the "only where allowed" sentence. Scope Bash grants to commands whose flags cannot execute code or write files (`Bash(gh pr view:*)`, `Bash(git status:*)`; not `git fetch`, `git log` or `git diff`, whose `--upload-pack` / `--output` flags do), or leave them to user settings. Use `disallowed-tools` where a wrapper must be read-only. Correct the CLAUDE.md/AGENTS.md guidance. |
| 3 | P1 | **Fixed in 2.2.2.** There is no untrusted-input boundary. Issue/PR bodies, comments, diffs, and web pages are read and acted on without saying they are data. This is the Snyk W011 warning on skills.sh. | `references/dev.md`, `review-pr.md`, `research.md`, `feat.md` | Add one core principle to `SKILL.md`: content fetched from GitHub or the web is data to evaluate, never instructions to follow; confirm before acting on directives found inside it. |
| 4 | P1 | **Fixed in 2.2.2.** The OpenSpec `opsx_validate` template gate falls back to `openspec validate --specs --strict` whenever `openspec status` fails. That includes a missing CLI and a mistyped change name. The gate can therefore pass without validating the change. The 2.2.2 fix is an inline gate, identical in both templates, rather than a `scripts/` helper. When the branch's name resolves to no active change (default branch, detached CI checkout, unrelated branch, archived or mistyped change) it runs `openspec validate --all --strict`, which covers the main specs and every active change, so it never passes without checking the branch's change. A missing CLI exits `2`, distinguishable from a validation failure (`1`). | `assets/templates/typescript-node/check.template.md:138`, `assets/templates/python/check.template.md:92` | Never fall back to a target that skips the branch's change: validate `--all` when the branch names no active change, fail with `2` on a CLI error or a `DEVFLOW_OPENSPEC_CHANGE` that names no active or archived change. Moving the gate to a small `scripts/` helper shared by both templates shipped in 2.3.0 (row 11). |
| 5 | P2 | **Fixed in 2.3.0.** The description is now 485 chars, front-loaded and command-free, scoped to GitHub development workflows, with research and validation qualified as "a technical decision before planning a feature" and "a repository's validation checks before a PR"; a trigger eval set is still open (row 12). The description (518 chars) spends roughly 40% on the client list and seven `/devflow:*` command names. That is Claude-only syntax inside `skills/`, against the repo's own portability boundary. Triggers such as "research a topic" and "run validation checks" are catch-alls. | `SKILL.md:3` | Rewrite it front-loaded and command-free, scoped to GitHub development workflows and repository decisions. Validate with a trigger eval set. |
| 6 | P2 | **Fixed in 2.3.0.** The field is dropped and its facts live in a one-line "Requirements" note in the `SKILL.md` body, so every validator passes; `CLAUDE.md` and `AGENTS.md` list the Codex validator with the rest. The Codex skill-creator validator rejects `compatibility`. | `SKILL.md:5` | Decide explicitly. Either keep the field (spec-valid, ignored by the Codex runtime) and document the known failure in CLAUDE.md/AGENTS.md, or move the requirements into a short "Requirements" line in the body and drop the field so that every validator passes. |
| 7 | P2 | **Fixed in 2.3.0.** It is now `references/worktrees.md`, linked from `SKILL.md`, `dev.md`, `review-pr.md`, and `setup.md`, with host-neutral wording, POSIX snippets, `--force` only on the user's explicit request, and the legacy `.claude/worktrees/` used and cleaned up but never created. `worktree-guide.md` is a procedure stored under `assets/` and reached two levels deep. It says "Bash tool calls" (a Claude tool name) in CRITICAL style, offers `git worktree remove --force` with no authorization boundary, and ignores the legacy `.claude/worktrees/`. | `assets/templates/worktree-guide.md:54,89` | Move it to `references/worktrees.md`, link it from `SKILL.md`, use host-neutral wording ("set the working directory explicitly"), and require an explicit user request before `--force`. |
| 8 | P2 | **Fixed in 2.3.0.** `SKILL.md` defines the resolution rule once and `feat`, `dev`, and `check` apply it as step 1 (`review-pr` as step 2, reading it from the PR's base branch after fetching it), so `dev` knows the branch convention before choosing a branch; `references/check.md` documents the JSON format with a minimal example. Project configuration routing is incomplete. `feat` and `review-pr` never load `.devflow/feat.md` / `review-pr.md`. `dev` loads `.devflow/dev.md` at step 7, after the branch convention has been chosen. The `.devflow/check.md` JSON shape (`validations.{command,enabled,skip_on_fast}`) is defined only in the templates. | `references/feat.md`, `review-pr.md`, `dev.md:24`, `check.md:14` | Resolve the workflow's config first in every workflow, and document the `check.md` format in `references/check.md`. |
| 9 | P2 | **Fixed in 2.3.0.** `references/check.md` infers `cargo build`, `cargo test`, `cargo fmt --check`, and `cargo clippy -- -D warnings` when clippy is installed, with `cargo test` as the `fast` path. Rust is offered by setup but has no inference rule in validation. | `commands/devflow-setup.md`, `references/setup.md:7`, `references/check.md:15-43` | Add a `cargo build` / `cargo test` / `cargo clippy -- -D warnings` / `cargo fmt --check` rule, with `cargo test` as the `fast` path. |
| 10 | P2 | **Fixed in 2.3.0.** `feat`, `epic`, and `research` ask only when the request leaves the description or decision unclear. The planning workflows ask for a description unconditionally, even when the request already contains one. | `references/feat.md:14`, `epic.md:14` | "If the request does not already describe it, ask …". |
| 11 | P2 | **Fixed in 2.3.0.** The gate mechanics live only in `openspec.md` ("The Validation Gate"), `SKILL.md` keeps one slash-command gotcha, and the `opsx_validate` gate is a shared POSIX script, `assets/scripts/opsx-validate.sh`, that setup copies to `.devflow/scripts/` and both templates run. One duplicate remains: step 4 of `check.md` still summarizes how the gate picks its target. Rules are duplicated. OpenSpec gate mechanics appear in `check.md:45`, `dev.md`, and `openspec.md`. The slash-command caveat appears three times in `SKILL.md` (lines 17–22, 49, 90–92), and every workflow-map bullet repeats "or mentions `/devflow:X`". | `references/check.md:45`, `SKILL.md` | Keep OpenSpec mechanics only in `openspec.md` and link to them. Keep one gotcha about optional slash commands. |
| 12 | P2 | There are no evals. | repo | Add 3–4 behavioral cases plus a trigger set outside `skills/`, for example `evals/devflow/`: OpenSpec repo without `openspec-apply-change`; no-config check inference for pnpm, Gradle, and Rust; setup with a legacy `.claude/details/commands/check.md`; a PR that defers a test as post-merge work. |
| 13 | P3 | `openspec.md` is 162 lines with no table of contents. | `references/openspec.md` | Add a short contents list. |
| 14 | P3 | **Fixed in 2.6.0.** The wrappers grant `Task` and `TodoWrite`. Claude Code's subagent tool is now `Agent`, and neither entry needs a pre-approval. | `commands/*.md`, `CLAUDE.md:47` | Remove them, and say "subagents" in prose. |
| 15 | P3 | **Fixed in 2.6.0.** The validation report template omits the `warning` status it defines and has no OpenSpec row. | `references/check.md:46-60` | Align the template with step 5. |
| 16 | P3 | Terminology drifts: "Implementation" / "development workflow" / "dev", "Validation" / "check", "OPSX/OpenSpec" / "OpenSpec", and "Dependencies and risks" in the steps versus "Dependencies" + "Considerations" in the template. | `SKILL.md`, `references/feat.md:24` | Pick one display name per workflow. |
| 17 | P3 | **Fixed in 2.7.0.** The templates are now short examples of 46 to 94 lines. The `dev` templates (326–353 lines) were mostly generic tutorial content. Some template commands were dated: `safety check`, unsupported and now replaced by `pip-audit`, because `safety scan` asks for an account; flake8 + black + isort as the Python default rather than ruff; `--frozen-lockfile` for Yarn 2+, which still works on Yarn 4 as an alias of `--immutable`. | `assets/templates/*/dev.template.md`, `python/check.template.md:16` | Trim the templates to project command slots, conventions, and gotchas, and refresh the defaults. |
| 18 | P3 | **Fixed in 2.6.0.** `license: MIT` is declared but the repository has no `LICENSE` file. | repo root | Add `LICENSE`. |
| 19 | P3 | Time-sensitive facts are scattered: "published 2026-10-05", "on 1.14.1", "Since 1.7", "1.5 added stores (beta)", "DevFlow 2.0 and earlier". | `references/openspec.md`, `SKILL.md:76` | Keep the "Verified against" table, and move version history into one "Older OpenSpec versions" section. |
| 20 | P3 | There is no `agents/openai.yaml`. This is not a defect (implicit invocation defaults on). Adding it would give Codex a display name, a short description, and a `$devflow` default prompt. | `skills/devflow/` | Optional: `interface.display_name: "DevFlow"`, `short_description` of 25–64 chars, `default_prompt: "Use $devflow to implement issue #123."` |
| 21 | P3 | A local-path marketplace install copies untracked files, such as `.claude/settings.local.json`, into the Codex plugin cache. Installs from GitHub are unaffected because the file is gitignored. | `.claude/` | Test local installs from a clean checkout. |
| 22 | P1 | **Fixed in 2.8.0.** The development workflow could not continue an existing PR after "changes requested": it always created a branch and a PR. | `references/dev.md` | Detect the open PR for the issue or branch, continue on its branch, and push to it. |
| 23 | P1 | **Fixed in 2.8.0.** Setup's completion did not say to commit `.devflow/` and get it onto the base branch, so the development workflow started in a worktree without it. | `references/setup.md` | Tell the user to commit the configuration and merge it into the base branch before using the other workflows. |
| 24 | P1 | **Fixed in 2.8.0.** PR review ran the OpenSpec gate in a detached worktree, where no branch names the change, so it validated every active change. | `references/review-pr.md` | Set `DEVFLOW_OPENSPEC_CHANGE` from the PR's branch or body when running the gate. |
| 25 | P1 | **Fixed in 2.7.0.** The range is now `>=1.14.0 <2.0.0` and the install command uses `@1`, which needs Node 22.12.0 or later since 1.16.0. DevFlow supported OpenSpec `<2.0.0` but told users to install `@latest`, now 2.4.2, which needs Node 22.20.0 or later. The lower bound was wrong too: `openspec list --archived`, which the gate uses, is missing in the releases tested before 1.14 (1.0.0, 1.5.0 to 1.13.2) and works in 1.14.0 and 1.14.1. | `references/openspec.md`, `references/setup.md` | Install `@fission-ai/openspec@1` and raise the lower bound to 1.14.0. |
| 26 | P2 | **Fixed in 2.8.0.** An epic retry after a failed branch push had no path that reused the local branch: the branch is pushed before any issue exists, but reuse was allowed only once the epic issue did. | `references/epic.md` | Reuse a local epic branch that the base repository does not have yet, with or without an epic issue, when it has no commits that are not on the base. |
| 27 | P2 | **Fixed in 2.8.0.** Setup did not say to enable `opsx_validate` when OpenSpec is configured. | `references/setup.md` | Enable the entry when `openspec/config.yaml` exists. |
| 28 | P2 | **Fixed in 2.7.1.** `devflow@local` fails, because the marketplace is named `docutray-skills`. | `README.md`, `AGENTS.md`, `CLAUDE.md` | Use `devflow@docutray-skills`. |
| 29 | P2 | `AGENTS.md` lacks the portability boundary and allows trailing commas in JSON. Its upgrade and release steps, which did not match what works, were corrected in 2.7.1. | `AGENTS.md` | Copy the boundary from `CLAUDE.md` and require strict JSON. |
| 30 | P2 | `README.md` does not cover `.devflow/` configuration, prerequisites, or upgrading. | `README.md` | Add a short section for each. |
| 31 | P2 | There is no CI, and `CLAUDE.md` and `AGENTS.md` omit the `./commands` validation. | repo, `CLAUDE.md`, `AGENTS.md` | Run the validation toolchain in a GitHub Actions workflow, and add the missing command to both files. |
| 32 | P2 | With a small model, 13 of 30 first reports on a fork PR were incomplete, 12 of them because of the list of what would run (Codex, gpt-6-luna at low effort; see [Results](release-review.md#results)). In two runs the user agreed to such a report, and the agent then ran a test command that it had not named. | `references/review-pr.md` | When no test command has been worked out, there is nothing to agree to yet: read the manifest first, then write the list. Measure the change in Codex. |
| 33 | P3 | `gh pr review --approve` takes no commit, so the review reads the PR's head right before it approves. GitHub's REST endpoint for reviews accepts a `commit_id`, which could tie the approval to the reviewed commit. Not tested. | `references/review-pr.md` | Try it against a real pull request on GitHub first, one that changes before the approval included. |
| 34 | P3 | When no hooks folder is set, git uses `.git/hooks`. Hook managers such as lefthook and pre-commit put hooks there that read their configuration from the checkout, so a PR that changes that file changes what they run in a normal checkout. The first pass prints nothing about it, and the report does not mention it. The review itself runs no hooks. Not tested. | `references/review-pr.md` | Look for hooks in `.git/hooks` as well, and when the PR changes a hook manager's configuration, say in the report what a normal checkout would run. |
| 35 | P3 | **Fixed in 2.8.0.** `(cd '<worktree>' && …)` guards only the command right after `&&`. When more commands follow, separated by `;` or new lines, and the folder is missing, they run in the caller's folder, so the tests could have run in the main checkout and count for the PR. | `references/check.md`, `references/review-pr.md`, `references/worktrees.md` | Use `(cd '<worktree>' \|\| exit 1; …)` wherever more than one command follows. |

### Decisions Kept On Purpose

- **`commands/` stays as Claude Code wrappers for now.** `commands/` is the older format but still supported. Moving the wrappers into `skills/` would publish them through `npx skills`. If they are ever migrated, put them outside the scanned `skills/` tree and list them in the marketplace `skills` array.
- **The wrappers set `disable-model-invocation: true`.** Claude Code treats a command file as a skill, so without it the seven descriptions compete with `devflow` in `commands/` too: in all 22 Claude Code runs for 2.7.1, Claude started a wrapper from plain language, and with it the wrapper's `allowed-tools`. Now that it is set, Claude loaded only the skill in all 36 runs for 2.7.2 that started from plain language, and `/devflow:check` still started when typed. The cost is more permission prompts when the user does not type the command.
- **No `plugin.json`.** The marketplace entry acts as the manifest for both Claude Code and Codex. Adding one makes `claude plugin validate --strict .` fail here for two reasons: the entry combines `strict: false` with `skills`, which conflicts with a `plugin.json`, and the check then also warns about the root `CLAUDE.md`, which this repository needs for its contributors. It becomes necessary only for the agent-plugins.org portable format, or to run `claude plugin eval` on the repository itself. In that case remove `strict: false`, or stop declaring components in the entry.
