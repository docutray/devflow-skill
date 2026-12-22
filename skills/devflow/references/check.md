# Validation Workflow

Use this when running DevFlow quality checks: tests, linting, type checking, build, or OPSX/OpenSpec validation.

## Inputs

- Optional `fast`: run the default test command plus the static checks (lint, format, type check) that need no build step. It skips builds, race detection, integration suites, and audits. Checks in a configured `check.md` follow their own `skip_on_fast` instead.
- Optional `verbose`: include full command output.

## Process

1. Resolve the `check` configuration as described in [Configuration](../SKILL.md#configuration). When it exists, run its enabled validations as described in [Configuration Format](#configuration-format).
2. If no config exists, infer checks from the repository as described in [Inferred Checks](#inferred-checks).
3. Run independent validations in parallel when the client supports parallel tool execution. Otherwise run them sequentially and preserve the same report format.
4. Include the OpenSpec validation gate only when `openspec/config.yaml` is present, and skip it when its configured entry is disabled. It validates the branch's change, only the main specs once that change is archived, or the main specs and every active change when the branch names none, and exits `2` for broken configuration rather than `1`; [The Validation Gate](openspec.md#the-validation-gate) defines how it picks its target and how to report each exit code.
5. Summarize each validation as `pass`, `warning`, `fail`, or `skipped`. A check that ran and exited with a broken-configuration code is `fail` with `broken configuration` in its notes. Only these codes mean that: `126` or `127` from any check (the command is not executable or not found), and the OpenSpec gate's codes as [The Validation Gate](openspec.md#the-validation-gate) defines them. Every other exit code keeps its tool's meaning; `pytest`, `tsc`, and `make`, for example, exit `2` for real failures. For a broken-configuration result, the follow-up is a setup fix, never a code fix, and it blocks whatever waits on that check passing, such as archiving the change. A check found only in a later JSON block is reported as [Configuration Format](#configuration-format) says.
6. If failures occur and the user requested implementation or autofix, fix only failures the current branch's changes caused, never another person's OpenSpec change or a spec the branch did not touch, and re-run the relevant checks. Stop after two fix attempts per check and report what still fails.

## Inferred Checks

The project's own commands come first: package scripts, task files, Makefiles, CI workflows, and documentation. The ecosystem rules below are fallbacks for the checks those leave out.

- **Never install.** Validation does not install project dependencies, tools, or toolchains, so leave out the install steps of a CI job; the workflow that prepares the checkout installs them, as [worktrees.md](worktrees.md) describes for a new worktree. When dependencies or a tool are missing, report the check as `skipped` with the command that installs them. A build tool fetching what the project already pins is fine: a committed Gradle or Maven wrapper, Cargo, Go modules, NuGet restore.
- **Never fix.** Do not pass a flag that rewrites files, such as `--fix`, `--write`, `-w`, or `-a`.
- **Optional tools only when configured.** Audits, race detection, and extra type checkers run only when the project already sets them up.

### Node and TypeScript

- **Package manager**: the `packageManager` field in `package.json`, then `devEngines.packageManager`, then the lockfile: `pnpm-lock.yaml`, `yarn.lock` (Yarn 2+ when it contains `__metadata:`), `bun.lock` or `bun.lockb`, otherwise npm. Do not assume Corepack, which Node 25 and later do not bundle.
- **Scripts**: run only those that exist, such as `<pm> run test`, `lint`, `typecheck` or `type-check`, and `build`. Use `bun run test`, since `bun test` is Bun's own runner and not the script. When the script is a bare `vitest`, which watches on a TTY, run `vitest run` through the exec form instead.
- **Exec form**, for a tool the project has installed: `npm exec --no -- <tool>`, `pnpm exec <tool>`, `yarn run <tool>`, or `bunx --no-install <tool>`. Keep npm's `--`: without it npm consumes the tool's own flags. pnpm may install when `node_modules` is stale, so write `pnpm --config.verify-deps-before-run=error` before both `run` and `exec`.
- **Type check** without a script: only when `tsconfig.json` exists and TypeScript is installed in the project (`node_modules/.bin/tsc`, or `yarn bin tsc` under Plug'n'Play). Otherwise an unrelated npm package named `tsc` can run. Use `tsc --noEmit`, or `tsc -b --noEmit` when `tsconfig.json` has `references`, because the plain form can pass there without checking the referenced projects. The `-b` form needs TypeScript 5.6 or later (report `skipped` on older versions) and may write `.tsbuildinfo` files: keep them out of commits.

### Python

- **Environment**: run tools through the project's environment, and only when it already exists, because most runners create an empty one otherwise:
  - `uv.lock` -> `uv run --no-sync <tool>` when `.venv` exists. Plain `uv run` installs packages and can rewrite the lockfile.
  - `poetry.lock` -> `poetry run <tool>` when `poetry env info --path` succeeds.
  - `pdm.lock` -> `pdm run <tool>` when `.venv` exists or `.pdm-python` names an existing interpreter. Do not probe with `pdm info`, which creates an environment.
  - `[tool.hatch.envs]` -> `<path>/bin/python -m <tool>`, where `<path>` is an existing directory printed by `hatch env find <env>`. `hatch run` creates the environment and installs changed dependencies.
  - Otherwise -> `.venv/bin/python -m <tool>`.
- **Tests**: `pytest`. Exit `5` means no tests were collected: report `warning`.
- **Lint and format**: `ruff check .` and `ruff format --check .` when ruff is configured. Keep flake8, `black --check`, or `isort --check` when those are what the project configures. **Types**: the configured checker, such as `mypy`.

### Go

- `go build ./...`, `go test ./...`, and `go vet ./...`. Keep vet as its own check: `go test` runs only a high-confidence subset of the vet checks. With a `go.work`, run them once in each listed module. `go build` writes an executable when it compiles a single main package: keep that file out of commits.
- `gofmt -l` over the tracked `.go` files. It exits `0` either way, so any output is a failure.
- `golangci-lint run` when a `.golangci.{yml,yaml,toml,json}` file exists and the binary is present. When the configuration and binary disagree on v1 or v2, report it. Never run `golangci-lint migrate`, which rewrites the configuration.

### Rust

- `cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo fmt --check`, and `cargo build --workspace`. Without `--workspace`, a workspace with a root package checks only that package. Add `--locked` to test, clippy, and build when `Cargo.lock` is tracked.
- Set `RUSTUP_AUTO_INSTALL=0` for every cargo command: with a `rust-toolchain.toml`, even a version query can install a toolchain. Run clippy only when `RUSTUP_AUTO_INSTALL=0 cargo clippy --version` succeeds.
- When `.config/nextest.toml` exists and nextest is installed: `cargo nextest run --workspace` plus `cargo test --workspace --doc`, which nextest does not cover.

### Ruby

- Prefix every command with `bundle exec` when a `Gemfile` is present, so the gems in `Gemfile.lock` are the ones that run. Run `bundle check` first and report `skipped` when gems are missing, since `bundle exec` can install them when Bundler's `auto_install` is set.
- Tests: `bundle exec rspec` when RSpec is configured, `bin/rails test` for a Rails app with `test/`, or `bundle exec rake test` for Rake-driven Minitest. Lint: `bundle exec standardrb` when `.standard.yml` exists, otherwise `bundle exec rubocop` or the configured linter.
- No `Gemfile` -> invoke `rspec`, `rake`, or `ruby -Itest` directly.

### JVM

- Prefer a committed wrapper over a system install, since the wrapper pins the build tool version. Use `gradlew.bat` / `mvnw.cmd` on Windows, and `sh gradlew` when the executable bit is missing. Without a wrapper, use `gradle`, `mvn`, or `sbt` according to `build.gradle`/`build.gradle.kts`, `pom.xml`, or `build.sbt`. When the project defines an aggregate task for CI, run that instead of these defaults.
- Gradle: `./gradlew build`, which runs `check` and therefore the tests. For `fast`, `./gradlew test`.
- Maven: `./mvnw verify`, which runs the `test` phase on the way. For `fast`, `./mvnw test`.
- sbt: read the version in `project/build.properties`. On 1.x, `sbt test`. On 2.x, where `test` is incremental and cached, `sbt testFull`, and `sbt test` for `fast`.

### Other Ecosystems

- .NET (`*.sln`, `*.slnx`, `*.csproj`): `dotnet test`, which also builds, plus `dotnet format --verify-no-changes` when `.editorconfig` exists.
- PHP (`composer.json`): Composer scripts first, otherwise `vendor/bin/pest` or `vendor/bin/phpunit`, whichever exists, plus `vendor/bin/phpstan analyse` when a `phpstan.neon*` file exists.
- Terraform (`*.tf`): `terraform fmt -check -recursive`, plus `terraform validate` only when the directory is already initialized. Never infer `terraform test`, which can create real, billable infrastructure.

## Configuration Format

`.devflow/check.md` is Markdown around one fenced JSON block holding `validations`. Each entry under it is one check, keyed by its name:

| Key | Meaning |
|---|---|
| `command` | Shell command, run from the root of the checkout being validated: the worktree when working in one. |
| `description` | What the check covers; use it in the report. |
| `enabled` | `false` keeps the entry but never runs it. |
| `skip_on_fast` | Optional. `true` skips the check when `fast` is requested. |

```json
{
    "validations": {
        "tests": {
            "command": "npm run test",
            "description": "Unit tests",
            "enabled": true
        },
        "build": {
            "command": "npm run build",
            "description": "Production build",
            "enabled": true,
            "skip_on_fast": true
        }
    }
}
```

Prose around the block may add project notes; follow them. The framework examples in [assets/templates](../assets/templates) show fuller configurations as two blocks: the main configuration and optional entries. When adapting them, merge the optional entries that apply into the single `validations` block; never copy the second block as it is. The configuration is the first block holding `validations`. Files written before 2.3.0 may also follow a template's layout and keep an added check, such as `opsx_validate`, in a later block. Do not run later blocks, since the ones in older templates were alternatives for other setups; instead, when a later block defines an enabled check that the first block lacks, report that check as `skipped` with a warning naming it, and recommend setup to consolidate the file. The OpenSpec gate is the exception: [The Validation Gate](openspec.md#the-validation-gate) treats such an enabled `opsx_validate` as absent and applies its rules by hand. Setup offers that consolidation.

## Report Template

```markdown
## Validation Results

| Check | Status | Notes |
|---|---|---|
| Tests | pass/warning/fail/skipped | ... |
| Lint | pass/warning/fail/skipped | ... |
| Typecheck | pass/warning/fail/skipped | ... |
| Build | pass/warning/fail/skipped | ... |
| OpenSpec | pass/warning/fail/skipped | Only when configured; name the target validated |

## Required Follow-Up

- ...
```

## Completion

Return a concise pass/fail summary. Include exact failing commands and actionable next steps when anything fails. Validation is a step inside other workflows, so hand control back to the workflow that invoked it rather than recommending a new one; when run on its own, recommend the workflow that fits the result.
