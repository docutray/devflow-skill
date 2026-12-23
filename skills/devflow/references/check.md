# Validation Workflow

Use this when running DevFlow quality checks: tests, linting, type checking, build, or OPSX/OpenSpec validation.

## Inputs

- Optional `fast`: run the default test command plus the static checks (lint, format, type check) that need no build step. It skips builds, race detection, integration suites, and audits. Checks in a configured `check.md` follow their own `skip_on_fast` instead.
- Optional `verbose`: include full command output.

## Process

[Core principle 9](../SKILL.md#core-principles) says whose code the checks may run. Two rules hold for every check, configured or inferred:

- **Never install.** Validation does not install project dependencies, tools, or toolchains; the workflow that prepares the checkout does, as [worktrees.md](worktrees.md#work-inside) describes for a new worktree. A build tool fetching what the project already pins is fine: a committed Gradle or Maven wrapper, Cargo, Go modules, NuGet restore, or pnpm switching to its `packageManager` version.
- **Never fix.** Validation does not rewrite source files, so it uses no flag such as `--fix`, `--write`, `-w`, or `-a`. A tool's own configuration can turn fixing on without any flag, so give the tools that allow it their opposite flag, in configured commands too: `ruff check --no-fix --no-fix-only`, `golangci-lint run --fix=false`, `standardrb --no-fix`. For RuboCop, look for `-a`, `-A`, or `--autocorrect` in `.rubocop` and `RUBOCOP_OPTS`: it has no opposite flag, so report the check as `skipped` when one is there.

When a configured command or project script does either itself, such as a `lint` script containing `--fix`, run the underlying tool without that step or flag instead, and mention it in the report.

Because no list of flags is complete, compare the files before the first check and after the last. Run this both times from the root of the checkout, each into its own temporary file outside the repository, and compare the two with `diff`. Keep both `-c` options, which keep git from running hooks. In a worktree, put the `cd` and the whole block in a subshell, `(cd '<worktree>' || exit 1; …)`, together with any check that you run in the same script, so that nothing runs in another folder when that one is missing:

```bash
{
  git -c core.hooksPath=/dev/null -c safe.bareRepository=explicit status --short
  git -c core.hooksPath=/dev/null -c safe.bareRepository=explicit diff --no-ext-diff --no-textconv HEAD
  git -c core.hooksPath=/dev/null -c safe.bareRepository=explicit ls-files -z --others --exclude-standard | xargs -0 cksum
} > '<temporary file>'
```

When a check changed a file that was there before, report that check as `warning`, whatever its exit code, and name the files: a tool that fixes as it goes can exit `0` for code that did not pass. When checks ran in parallel and you cannot tell which one did it, say so. Mention new files in the notes. Never revert any of it, because the files may also hold the user's own work. `git status` alone is not enough: it prints the same line for a file that was already modified.

Before the first check, a focused test included, look for worktrees inside the checkout as [Worktrees Inside the Checkout](#worktrees-inside-the-checkout) describes: some tools would run their code.

1. Resolve the `check` configuration as described in [Configuration](../SKILL.md#configuration). When it exists, run its enabled validations as described in [Configuration Format](#configuration-format).
2. If no config exists, infer checks from the repository as described in [Inferred Checks](#inferred-checks).
3. Run independent validations in parallel when the client supports parallel tool execution. Otherwise run them sequentially and preserve the same report format.
4. Include the OpenSpec validation gate only when `openspec/config.yaml` is present, and skip it when its configured entry is disabled. It validates the branch's change, only the main specs once that change is archived, or the main specs and every active change when the branch names none, and exits `2` for broken configuration rather than `1`; [The Validation Gate](openspec.md#the-validation-gate) defines how it picks its target and how to report each exit code. When it had nothing to validate, it exits `0` and is a `warning`.
5. Summarize each validation as `pass`, `warning`, `fail`, or `skipped`. A check that ran and exited with a broken-configuration code is `fail` with `broken configuration` in its notes. Only these codes mean that: `126` or `127` from any check (the command is not executable or not found), and the OpenSpec gate's codes as [The Validation Gate](openspec.md#the-validation-gate) defines them. Every other exit code keeps its tool's meaning; `pytest`, `tsc`, and `make`, for example, exit `2` for real failures. One exception, for every check except the OpenSpec gate: when the output shows that a tool, or a dependency declared in the project's manifest or lockfile, is not installed, report `skipped` with the install command, whatever the exit code. A missing module that the project does not declare, or that is still missing after the install, is a `fail`. `126` and `127` then remain for a wrong command or a missing script. A test check that ran no tests is `warning`, as [No Tests Ran](#no-tests-ran) describes. For a broken-configuration result, the follow-up is a setup fix, never a code fix, and it blocks whatever waits on that check passing, such as archiving the change. A check found only in a later JSON block is reported as [Configuration Format](#configuration-format) says.
6. If failures occur and the user requested implementation or autofix, fix only failures the current branch's changes caused, never another person's OpenSpec change or a spec the branch did not touch, and re-run the relevant checks. Stop after two fix attempts per check and report what still fails.

## No Tests Ran

When the output shows that no test ran, report the test check as `warning` with that reason in the notes, whatever the exit code: some tools exit `0`, and others `1`, `4`, `5`, or `8`. A skipped test did not run. Three cases are different:

- Test files that cannot be loaded or compiled are a `fail`, although the tool then counts no tests either.
- A tool or script that does not count its tests, such as `node test.js`, shows nothing either way. Its exit code decides, and a `pass` carries the note that the output does not say how many tests ran.
- Modules without tests are normal next to modules that have them. One test that ran in any module is enough.

| Tool | No test ran when |
|---|---|
| `go test` | every `ok` line ends in `[no tests to run]`, or there is no `ok` line, only `[no test files]` |
| `cargo test` | every `test result:` line says `0 passed; 0 failed`; nextest prints `0 tests run`. A target with `harness = false` prints no such line: it does not count its tests |
| `dotnet test` | no summary has a passed or failed test; without a test project it prints nothing about tests |
| Gradle | every test task says `NO-SOURCE` or `SKIPPED`, the build fails because a task "did not discover any tests", or no `build/test-results/*/TEST-*.xml` has a test that was not skipped. Older versions print nothing about it. `UP-TO-DATE` and `FROM-CACHE` tasks ran before, and count |
| Maven | no `Tests run:` line has more tests than its `Skipped:`; without such a line, as with `-q`, no `TEST-*.xml` that this run wrote in `target/surefire-reports/` has a test that was not skipped |
| Vitest, Jest, Mocha, AVA, Playwright | it says that it found no tests or no test files, or the summary has no passed or failed test, as in `0 passing` |
| `node --test` | the summary says `tests 0`, or all of them were skipped; it counts a file that defines no test as one passed test, with the file's path as its name |
| npm's default `test` script | `Error: no test specified` |
| `pytest` | exit `5`, or every test was skipped |

For any other tool that counts its tests, look for the number in its output in the same way.

## Worktrees Inside the Checkout

DevFlow keeps worktrees, a PR's review worktree among them, inside the main checkout. Git ignores them, but several tools do not, and then run another branch's tests or report its files. From the root of the checkout being validated:

```bash
find .devflow/worktrees .claude/worktrees -mindepth 1 -maxdepth 1 -type d 2>/dev/null
```

When it prints nothing, there is nothing to exclude. Otherwise read [check-exclusions.md](check-exclusions.md) before the first check, and keep every check, configured or inferred, out of the folders it names. When a tool cannot be kept out, do not run it: report the check as `skipped`, name the worktrees, and say that a permanent setting or removing them solves it. Do not remove them yourself for this.

## Inferred Checks

The project's own commands come first: package scripts, task files, Makefiles, CI workflows, and documentation. The ecosystem rules below are fallbacks for the checks those leave out.

When a rule needs an environment or tool that is missing, report the check as `skipped` with the command that installs it. Audits, race detection, and extra type checkers run only when the project already sets them up.

### Node and TypeScript

- **Package manager**: the `packageManager` field in `package.json`, then `devEngines.packageManager`, then the lockfile: `pnpm-lock.yaml`, `yarn.lock` (Yarn 2+ when it contains `__metadata:`), `bun.lock` or `bun.lockb`, otherwise npm. Do not assume Corepack, which Node 25 and later do not bundle.
- **Scripts**: run only those that exist, such as `<pm> run test`, `lint`, `typecheck` or `type-check`, and `build`. Use `bun run test`, since `bun test` is Bun's own runner and not the script. When the script is a bare `vitest`, which watches on a TTY, run `vitest run` through the exec form instead. When a workspace root lacks a script that its packages define, run it across them: `pnpm -r run <script>`, or `npm run <script> --workspaces --if-present`.
- **Exec form**, for a tool the project has installed: `npm exec --no -- <tool>`, `pnpm exec <tool>`, `yarn run <tool>`, or `bunx --no-install <tool>`. Keep npm's `--`: without it npm consumes the tool's own flags. pnpm may install when `node_modules` is stale, so write `pnpm --config.verify-deps-before-run=error` before `run`, `-r run`, and `exec`.
- **Type check** without a script: only when `tsconfig.json` exists and TypeScript is installed in the project (`node_modules/.bin/tsc`, or `yarn bin tsc` under Plug'n'Play). Otherwise an unrelated npm package named `tsc` can run. Use `tsc --noEmit`, or `tsc -b --noEmit` when `tsconfig.json` has `references`, because the plain form can pass there without checking the referenced projects. The `-b` form needs TypeScript 5.6 or later (report `skipped` on older versions) and may write `.tsbuildinfo` files: keep them out of commits.
- **Vue, Svelte, and Astro files**: `tsc` skips them without a word. When the project has any, use its own checker instead, if it is installed: `vue-tsc --noEmit` (`vue-tsc -b --noEmit` with `references`), `svelte-check`, or `astro check`, which also needs `@astrojs/check`. Each one checks the plain TypeScript files too. When it is not installed, report a passing `tsc` as `warning`, even when a project script runs it, and say which files it did not check.
- **TS6310** in the output of `tsc -b --noEmit`, in a configured check too, is not a type error: it appears whenever a project that has files of its own also has references, and it can hide real errors. Any other error printed with it is real, so report `fail`. When TS6310 is the only error, rely on the project's build script if that type-checks and runs here, otherwise report the type check as `skipped` with this reason.

### Python

- **Environment**: run tools through the project's environment, and only when it already exists, because most runners create an empty one otherwise:
  - `uv.lock` -> `uv run --no-sync <tool>` when `.venv` exists. Plain `uv run` installs packages and can rewrite the lockfile.
  - `poetry.lock` -> `poetry run <tool>` when `poetry env info --path` succeeds.
  - `pdm.lock` -> `pdm run <tool>` when `.venv` exists or `.pdm-python` names an existing interpreter. Do not probe with `pdm info`, which creates an environment.
  - `[tool.hatch.envs]` -> `<path>/bin/python -m <tool>`, where `<path>` is an existing directory printed by `hatch env find <env>`. `hatch run` creates the environment and installs changed dependencies.
  - None of the above -> the first of these that has the tool: `.venv/bin/python -m <tool>`, `venv/bin/python -m <tool>`, or `<tool>` itself when it is on `PATH`, which covers an active conda or Pipenv environment and CI images.
- **Tests**: `pytest`. Exit `5` means that [no tests ran](#no-tests-ran).
- **Lint and format**: `ruff check --no-fix --no-fix-only .` and `ruff format --check .` when ruff is configured. Keep flake8, `black --check`, or `isort --check` when those are what the project configures. **Types**: the configured checker, such as `mypy`.

### Go

- `go build ./...`, `go test ./...`, and `go vet ./...`. Keep vet as its own check: `go test` runs only a high-confidence subset of the vet checks. With a `go.work`, run them once in each listed module. `go build` writes an executable when it compiles a single main package: keep that file out of commits.
- Set `GOTOOLCHAIN=local` for every go command, so a newer `go` line in `go.mod` cannot download a toolchain. When go then refuses to run, report `skipped` with the version it needs.
- `gofmt -l` over the tracked `.go` files. It exits `0` either way, so any output is a failure.
- `golangci-lint run --fix=false` when a `.golangci.{yml,yaml,toml,json}` file exists and the binary is present. When the configuration and binary disagree on v1 or v2, report it. Never run `golangci-lint migrate`, which rewrites the configuration.

### Rust

- `cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo fmt --check`, and `cargo build --workspace`. Without `--workspace`, a workspace with a root package checks only that package. When `Cargo.lock` is tracked, add `--locked` to every command except `cargo fmt`, nextest included.
- Set `RUSTUP_AUTO_INSTALL=0` for every cargo command: with a `rust-toolchain.toml`, even a version query can install a toolchain. Run clippy only when `RUSTUP_AUTO_INSTALL=0 cargo clippy --version` succeeds.
- When `.config/nextest.toml` exists and nextest is installed: `cargo nextest run --workspace` instead of `cargo test`. Add `cargo test --workspace --doc`, which nextest does not cover, only when a member has a library target: it exits `101` otherwise.

### Ruby

- Prefix every command with `bundle exec` when a `Gemfile` is present, so the gems in `Gemfile.lock` are the ones that run. Run `bundle check` first and report `skipped` when gems are missing, since `bundle exec` can install them when Bundler's `auto_install` is set.
- Tests: `bundle exec rspec` when RSpec is configured, `bin/rails test` for a Rails app with `test/`, or `bundle exec rake test` for Rake-driven Minitest. Lint: `bundle exec standardrb --no-fix` when `.standard.yml` exists, otherwise the configured linter, such as `bundle exec rubocop`, when one is set up.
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
