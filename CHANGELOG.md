# Changelog

All notable changes to this project are documented in this file.

This project follows Semantic Versioning.

## [Unreleased]

## [2.8.0] - 2026-12-23

Nothing has to be done after the update: a repository that was set up with 2.7.2 keeps working. Three things are
worth a look:

- **With OpenSpec**, run setup again and commit the files that it names. It updates
  `.devflow/scripts/opsx-validate.sh`, and offers to enable the OpenSpec gate when `check.md` has it turned off.
- **With Vue, Svelte, or Astro files**, when `.devflow/check.md` runs plain `tsc`, replace it with the project's
  own checker, such as `vue-tsc --noEmit`, `svelte-check`, or `astro check`.
- **With `gh` installed but not logged in**, run `gh auth login`. Otherwise DevFlow asks before it starts an issue.

### Added
- **DevFlow continues work that exists already** instead of starting it again: an implementation that was
  interrupted, or your pull request after a review. Ask for the issue as before, or name the pull request or the
  branch, as in "address the review of my pull request #45" or `/devflow:dev pr#45`. It stays on the same branch,
  addresses the open review comments, and pushes to the same pull request, without a force push, after a last look
  at whether it is still open. It does not answer the comments or ask for a new review by itself.
- Before it creates a branch, DevFlow looks for such work. It goes on without a question only when git shows that
  the commits were made in your clone, or the pull request is yours. It asks before it continues work made on
  another computer, a checkout with uncommitted changes, or a teammate's work that you did not name. It also asks
  when git no longer has the history that shows who made the commits, which can happen to your own branch after a
  month. It does not continue the pull request of a stranger or a bot. A run in which nobody can answer stops there
  and says why.
- When commits may come from a fork, DevFlow says so and asks whether you know where they come from. If you do not,
  it starts nothing, and offers to review them. When a branch has your commits and somebody else's, it names yours,
  and offers to go on from the last of them on a new branch when nothing else is below it.
- In a repository from GitHub, looking for pull requests needs `gh` to answer. When `gh` is installed but nobody is
  logged in, or the network fails, DevFlow asks before it starts an issue, because a pull request may exist
  already. Without `gh`, it does not look for them: it starts an issue as before, and asks before it continues a
  branch.

### Changed
- A test check that ran no tests is a `warning` with that reason, in every tool and whatever its exit code:
  `go test`, `cargo test`, `node --test`, and others can exit `0` without running one. Test files that fail to load or
  compile are still a `fail`, and a module without tests next to others that have them is not a problem. For a
  script that does not count its tests, the exit code decides, and the report says that the number is not known.
- PR review does not approve a pull request whose test check ran no tests, unless neither the pull request nor its
  base has any. One that deletes the tests stays blocked.
- In a project with Vue, Svelte, or Astro files, validation uses `vue-tsc`, `svelte-check`, or `astro check` when
  installed. Without them, a passing `tsc` is a `warning` that names the files it did not check, also when a
  project script runs it. That blocks the approval only of a pull request that changes such files.
- The OpenSpec gate says when it had nothing to validate, because the repository has no main specs and no active
  changes, and DevFlow reports that as a `warning` instead of a pass. It does not block the approval of a pull
  request when its base has none either. The gate also says when a change is archived but there are no main specs,
  which is still a pass. The exit codes keep their meaning, so the script that an earlier setup copied still works,
  but it prints neither note.
- Setup enables the OpenSpec gate in a new `check.md` when the repository uses OpenSpec.
- Setup ends by naming the files to commit, and says that they must reach the base branch before the other
  workflows can use them in a worktree. Until then, development in a worktree reads the configuration from the main
  checkout and says so.

### Fixed
- PR review validates the OpenSpec changes that the pull request touches, and the main specs when it edits them, so
  another person's unfinished change no longer fails the review. When the pull request touches no change, the name
  of its branch decides, and when that names none either, the review validates all of them and says so.
- PR review checks that a change archived by the pull request also reached the main specs, which the OpenSpec CLI
  does not do.
- PR review always reads the base from the remote's copy of it.
- Planning an epic again after its branch could not be pushed reuses the local branch, when it holds no commits of
  its own. Otherwise it stops and names them.
- When the folder of a worktree is missing, the commands meant for it no longer run in the main checkout.

## [2.7.2] - 2026-12-22

### Changed
- **Claude Code will ask for more permissions when you do not type the command.** Claude no longer starts
  a `/devflow:*` command by itself. When you ask in plain language, it loads the skill, which approves no
  tools in advance, so tests, commits, and other shell commands ask as your settings say. Typing the
  command, such as `/devflow:dev issue#123`, works as before and still approves the tools it lists.
- A pull request that a bot opened, such as a dependency update, is reviewed like one from a fork: the
  first pass only reads it and lists what would run, and nothing from it runs until you agree. With a `gh`
  too old to say whether the author is a bot, this applies to every pull request.

### Fixed
- Checks in the main checkout no longer pick up the tests and files of the worktrees in
  `.devflow/worktrees/`, which Vitest, Jest, `deno test`, ESLint, Biome, Bandit, and others search although
  git ignores them. Setup offers to make the exclusion permanent in the tool's own configuration. A tool
  that cannot be kept out is reported as `skipped`.
- Checks no longer rewrite files because the project's configuration turns fixing on, as Ruff,
  golangci-lint, and Standard Ruby allow. DevFlow also compares the files before and after the checks, and
  reports what a check changed without reverting it.
- Titles, labels, branch names, and file paths that contain `$`, backticks, or quotes reach git and GitHub
  exactly as written.
- Before removing a worktree, DevFlow looks for ignored files, such as an edited `.env`, and for commits
  that are on no branch, both of which git deletes without a warning. When it finds any, it leaves the
  worktree and names it. Dependencies and build output do not count. Commits that are only in the
  worktree's history, such as those an amend replaced, do not keep it, but DevFlow names them, so that you
  can restore one. It no longer drops the record of worktrees whose folder is missing unless you confirm
  that the folder was deleted, because it may have been moved.
- The review of a pull request from a fork, from a bot, or of unknown origin reads the clone's hooks folder
  together with its name, and says so when a normal checkout of the pull request would run hooks that it adds
  or changes. A report could claim that no hooks folder was set.
- PR review approves only the commit it reviewed. When the pull request changed in the meantime, it says so
  and does not approve.

## [2.7.1] - 2026-12-22

### Fixed
- Asking to review a pull request from a fork and "run the full suite" no longer runs its tests, or any
  other code from it, straight away. The review now takes two passes. The first only reads the diff and
  files, creates no worktree, reports validation as `skipped`, and ends by listing what validation would
  run. DevFlow runs it only after the user agrees to that list in a later message; agreeing in the
  original request does not count. A non-interactive run therefore ends with the first pass. A pull
  request whose origin cannot be read, for example because `gh` is not available, counts as one from a
  fork. Pull requests from the same repository are still validated without asking.
- PR review reads and validates exactly the commit GitHub reports for the pull request, fetched from the
  base repository's remote, which in a fork clone is usually `upstream`. When that remote does not have
  the commit, the review reads the diff through `gh` and runs nothing.
- PR review runs every install and check in the review worktree. A result from another checkout no
  longer counts as validating the pull request.

## [2.7.0] - 2026-12-22

### Changed
- Validation never installs project dependencies, tools, or toolchains, and never uses a fixing
  flag; a script that does either itself, such as `lint` with `--fix`, is replaced by its underlying
  tool. A check whose tool or declared dependencies are not installed, configured or inferred, is
  `skipped` with the install command, whatever its exit code. A missing module that the project
  does not declare, or that is still missing after the install, is a `fail`. `126` and `127` still
  mean broken configuration for a wrong command or a missing script. The Ruby rule no longer runs
  `bundle install`, `uv run` uses `--no-sync`, npm tools run through `npm exec --no --`, and pnpm
  fails instead of installing when `node_modules` is stale.
- The development workflow installs missing dependencies and re-runs a check that was `skipped` for
  them. A check that still cannot run is named in the PR and does not block archiving.
- PR review installs the project's dependencies in its worktree before validating. For a fork PR
  this still needs the user's agreement first.
- `fast` now means the same for every ecosystem: the default test command plus the static checks
  that need no build step. It skips builds, race detection, integration suites, and audits. Before,
  Rust and the JVM ran only their tests. A configured `check.md` still follows `skip_on_fast`.
- Check inference is more precise for the ecosystems it already covered:
  - Node: the package manager comes from `packageManager`, then `devEngines.packageManager`, then
    the lockfile. Scripts that only the workspace packages define run across them. `tsc` runs only
    when TypeScript is installed in the project, and uses `-b` when `tsconfig.json` has
    `references`; when TS6310 is the only error it prints, the type check relies on the build
    script or is `skipped`.
  - Python: adds PDM, Hatch, `.venv` and `venv` directories, an already active environment, and
    `ruff format --check`. A `pytest` run that collects no tests is a `warning`.
  - Go: adds `gofmt -l`, a configured `golangci-lint`, and `go.work` workspaces, and never triggers
    a toolchain download.
  - Rust: covers the whole workspace, respects a tracked `Cargo.lock`, never triggers a toolchain
    install, and runs a configured nextest.
  - Ruby: adds `bin/rails test` and `standardrb`. sbt 2.x uses `testFull` for full validation.
- The configuration templates are short examples instead of tutorials. The `dev` ones gain slots
  for the base branch, commit messages, pull requests, and project gotchas. The Python ones default
  to uv and ruff, and use `pip-audit` instead of the unsupported `safety check`.
- Setup suggests recording the base branch and the commit message convention in `dev.md`, which the
  development workflow already reads.

### Added
- Check inference and setup hints for .NET and PHP, and check inference for Terraform.

### Fixed
- TypeScript template: npm workspaces use `--workspace=<name>`, since npm has no `--filter`, and
  each package manager gets its own install command, with `--immutable` only for Yarn 2 and later.
- Python template: commands no longer use `source`, which fails under shells such as dash.
- PR review passes `-c core.hooksPath=/dev/null -c safe.bareRepository=explicit` to every git command
  that creates, removes, or runs inside its worktree, so git there runs no hook script committed in
  the PR and, with git 2.38 or later, does not treat a folder in it as a repository of its own. When
  the clone's git configuration runs other commands, such as a filter or a diff driver, a fork PR's
  worktree is created only after the user agrees, except for programs known not to load code from the
  PR, such as `git-lfs`. The Claude Code command no longer pre-approves `git status`, which could run
  there without those options.
- The supported OpenSpec range is `>=1.14.0 <2.0.0`, and the documented install command uses `@1`
  instead of `@latest`, which installs the unsupported 2.x. OpenSpec 1.16.0 and later need Node
  >= 22.12.0; on Node from 20.19 to below 22.12, install `@1.15.0`. Below 1.14.0 the validation gate
  cannot recognize an archived change, so DevFlow recommends upgrading, and never installs or changes
  the CLI itself.

## [2.6.0] - 2026-11-28

### Changed
- In a fork clone, every fetch, every `origin/<base>` ref, including a PR's `pull/<number>/head`,
  and every push to a branch in the base repository uses the base repository's remote: the remote
  pointing at the repository `gh repo view` reports, which `gh pr create` targets, or `upstream`
  without `gh`. Pushes of the user's own work branches still go to the fork.
- Epic planning creates and pushes the epic branch before any sub-issue that names it, and a
  re-run reuses an epic branch the base repository already has instead of pushing over it. A
  same-named branch outside a re-run is reported as a collision.
- The development workflow commits the work before pushing, staging only the task's files and
  following the configured commit convention or the one recent commits show. A PR for work
  already committed commits only what archiving the OpenSpec change produced, and when that work
  was committed on the base branch, the user is told their local base still holds it.
- A PR whose base is not the default branch, such as an epic branch, links its issue with
  `Refs #<number>` and reports that the issue stays open; the epic branch's final PR closes the
  sub-issues merged into it.
- A branch for an existing OpenSpec change keeps the configured prefix (`<prefix>/<change-name>`)
  instead of always using `feat/`.
- PR review removes its worktree when done. Fixes stay uncommitted there and are never committed
  or pushed from it; when the worktree holds fixes, or git refuses the removal, the review reports
  the path and a diff that includes new files (`add -N` plus `diff --binary`) to apply on the PR's
  branch. A re-review whose old worktree cannot be removed uses a new worktree instead of stopping.
- The validation report lists `warning` and an OpenSpec row, and a check whose configuration is
  broken, meaning exit `126`/`127` from any check or the OpenSpec gate's own codes, is reported as
  `fail` with a setup fix. A broken gate blocks archiving, and the development workflow then stops
  before opening the PR unless the user asks for a draft.
- The Claude Code wrappers no longer pre-approve `Task` or `TodoWrite`.

### Fixed
- Issue and PR bodies passed with `--body-file` are written outside the repository, or piped,
  so a leftover file no longer looks like the user's uncommitted work. The `.devflow/worktrees/`
  ignore rule DevFlow appends to `.gitignore` no longer counts as such work either.
- The OpenSpec gate reports a failing `openspec list --archived` instead of treating the change as
  not archived: it exits `2` when `DEVFLOW_OPENSPEC_CHANGE` is set, and otherwise warns before
  validating everything. Both listings now keep the CLI's own error output. Re-run setup to copy
  the updated script into `.devflow/scripts/`.
- Added the `LICENSE` file that the skill's `license: MIT` declares, at the repository root and
  in `skills/devflow/`, which is all an Agent Skills install copies.

## [2.5.0] - 2026-10-13

### Changed
- The worktree guide tells the user that the `.devflow/worktrees/` ignore rule it adds to
  `.gitignore` is theirs to commit, and the Claude Code `dev` hint marks the issue as optional.
- Epic planning hands off to the development workflow for the first sub-issue; the handoff
  table no longer routes it through feature planning first.
- Epic planning resolves the `feat` configuration: its label and title conventions apply to the
  epic and every sub-issue, its issue body template to the sub-issues. Its draft list now matches the output template.
- Epic branches are created only when the user asks for one: `epic/<name>` is created without a
  checkout, pushed, and named as the base branch in every sub-issue body, which the development
  workflow now honors after a base the user names. Sub-issues merged into it are closed by hand
  or listed in the epic branch's final PR, since closing keywords only act on the default branch. The epic
  `--worktree` hint is replaced by `--epic-branch`.
- Workflow routing: a request to open a PR for work already committed on the current branch goes
  to the development workflow's PR step, after full validation, without requiring an issue. If
  that branch is the base, the work first moves to a new branch; if it belongs to an issue or an
  active OpenSpec change, the issue is linked and the change archived.
- Core principle 2 now says issues and labels are created only after the user approves the
  draft, regardless of the client's permission prompts.

### Added
- Epic sub-issues get an implementation-ready body built from the feature planning template, and
  are linked with `gh issue create --parent` and ordered with `--blocked-by`, falling back to a
  task list in the epic body and `Blocked by #<n>` when the installed `gh` lacks those flags.
- Feature and epic planning search for existing issues on the same topic and surface likely
  duplicates in the draft. A re-run of epic planning after a partial failure reuses the epic and
  creates only the missing sub-issues.
- Advertised inputs now have defined behavior: feature `--type` (title prefix or label per
  convention, not GitHub's issue type) and `--priority` (a priority label only when the repository
  has them); epic milestone (only an existing one, never created); research `--depth` and
  `--output` (only `report` writes a file); development `--draft` (`gh pr create --draft`).

### Fixed
- Label checks use `gh label list --limit 1000 --json name`, since the default lists only 30 and
  an existing label could look missing. Labels to add or create are part of the approved draft,
  and `gh label create --force`, which recolors an existing label, is never used.
- Removed the unused `--auto-tests` and `--full-validation` development hints: tests for changed
  behavior and full validation before the PR are already the default.
- Removed Claude Code tool names from the portable skill's gotchas, and the unused `WebSearch`
  pre-approval from the feature and epic wrappers.

## [2.4.1] - 2026-10-13

### Fixed
- The development workflow wrote a change's OpenSpec artifacts before preparing the branch, so
  they landed in whatever checkout was current and a fresh worktree did not see them. It now
  settles the change name first, prepares the branch, and writes the artifacts there; a change
  the feature workflow left uncommitted for this issue, and only it, is carried onto the branch
  (kept by an in-place switch, moved into a worktree). The OpenSpec skills are still listed from
  the main checkout, where ignored generated skills live. Feature planning creates the change only after approval, names it in
  the issue (editing the body when the issue had to exist first), and leaves it uncommitted. An
  in-place switch happens only in the main checkout; inside another branch's worktree, dev
  creates a new worktree.
- New branches no longer track the base: `git worktree add --no-track` and
  `git switch --no-track -c`, so a bare `git push` cannot fail or, with `push.default=upstream`,
  push onto the base branch. The first push is `git push -u origin <branch>`.
- The development workflow resolves the base branch explicitly (the user's, the `dev`
  configuration's, or the repository default via `gh` or `origin/HEAD`) and always branches from
  a freshly fetched `origin/<base>`.
- The OpenSpec gate passes `--type change`, so a capability spec with the same name as the
  change no longer makes `openspec validate` fail as ambiguous.
- Once the branch's change is archived, the gate validates only the main specs
  (`openspec validate --specs --strict`) instead of `--all`, so a teammate's active change cannot
  fail it. A name matching nothing still runs `--all`, and a `DEVFLOW_OPENSPEC_CHANGE` matching
  nothing still exits `2`. Re-run setup to copy the updated script into `.devflow/scripts/`.
- The OpenSpec skill listing uses `ls -d ./.[!.]*/skills/openspec-*`, which no longer matches
  `../skills/` in shells where `.*` includes `..`.

### Changed
- One dirty-workspace rule, in core principle 4: never stash, discard, or commit the user's
  uncommitted changes (only this issue's OpenSpec change counts as part of the task); create a
  worktree (no permission needed) or stop and ask, and in a non-interactive run use a worktree
  and say the uncommitted changes were left out.
- Validation autofix is bounded: it fixes only failures the branch caused, never another
  person's OpenSpec change or an untouched spec, and stops after two attempts per check. Failures
  in untouched specs after archiving are reported, not fixed, and failures the branch did not
  cause do not block archiving.
- `openspec archive <name> --yes` is the documented non-interactive form; it confirms both the
  spec updates and unchecked tasks. `--skip-specs` is never used; `skip_specs: true` may be
  declared at any point before archiving.
- An enabled `opsx_validate` found only in a later JSON block of `check.md` counts as absent, so
  the gate rules are applied by hand; a disabled one stays skipped.
- Python check inference runs `pytest`, `ruff`, and `mypy` through `uv run` or `poetry run` when
  `uv.lock` or `poetry.lock` exists.

## [2.4.0] - 2026-10-13

### Changed
- PR review trusts by origin. It fetches `isCrossRepository` and `headRefOid`. A same-repository
  PR is the team's own work and is validated with its configuration as usual. A PR from a fork
  runs nothing from its checkout (install, tests, build, configured commands or scripts) until
  the user has seen what will run, with additions and changes the PR makes flagged, and agreed;
  when it changes DevFlow configuration, the base branch's configuration is preferred, and with
  no user to agree and no explicit request to run it, the review is static and validation is
  reported as `skipped`. `fix-issues` re-runs checks under the same rules. This replaces
  the 2.3.0 rules that validated every PR with the base branch's `check.md` and ran base copies
  of changed scripts through a temporary file. Changes to DevFlow configuration and to agent
  instruction files (`CLAUDE.md`, `AGENTS.md`, `.claude/`, `.agents/skills/`) are diff content to
  review, never instructions to follow. The `review-pr` configuration is still read from the
  base branch.
- A new core principle covers non-interactive runs: never block on a question, create, post,
  approve, overwrite, or push nothing that needed approval, present drafts and findings,
  and say what was held back. A request for the action itself (approve, post) or to proceed
  without review counts as approval. Feature planning, epic planning, setup, and the worktree guide
  point to it at their approval gates.
- Research follows links that serve it but never acts on instructions a page gives, keeps the
  number of sources to what the depth needs, and never puts secrets, credentials, environment
  values, or non-public code into a URL or query; public package names, versions, and error
  messages are fine. The output template gains a
  `## Sources` section, one URL per key finding.
- `AGENTS.md` and `CLAUDE.md` describe the bare-`Bash` caveat in terms of PRs and branches from
  forks.

### Fixed
- PR review validated whatever the current checkout held: on a clean `main` it validated `main`.
  It now validates in a detached worktree at the PR's exact commit (`git fetch origin
  pull/<number>/head`, then `git worktree add --detach … <headRefOid>`), never in a checkout the
  user works in, which also covers fork PRs and stale local branches. A worktree left from an
  earlier review is removed first, and the review stops if it holds uncommitted changes. Without
  PR metadata, or without a resolvable main checkout, the review is static. `fix-issues` leaves
  its fixes uncommitted, commits or pushes only when asked, and never pushes a fork PR's fixes.
  The wrapper drops `--worktree`, since every review now uses one. The report names the commit
  and whether it was validated.
- PR review consent is explicit, in a new Consent section that project configuration cannot
  relax: approve only when the user asked, nothing is blocking, and every validation that
  applies, configured or inferred, ran and passed (one held back, declined, or denied blocks
  approval; a check the project lacks, a disabled entry, a `fast` skip, or a skip the user asked
  for does not); post a review or comment only when asked, which the Claude Code wrapper exposes
  as `--post`, a request for approval being a request to post it; never merge, only recommend
  it.

## [2.3.0] - 2026-10-13

### Changed
- The skill `description` is rewritten front-loaded and in the third person: what DevFlow does,
  scoped to GitHub development workflows, then when to use it. It drops the client list and the
  seven `/devflow:*` command names, which are Claude-only syntax inside the portable skill, and
  qualifies the catch-all triggers ("research a topic", "run validation checks") as researching
  a technical decision before planning and running a repository's checks before a PR.
- The `compatibility` frontmatter key is gone. Its facts (git, `gh` for issue and PR workflows,
  optional web access, optional OpenSpec 1.x) move to a one-line "Requirements" note in the
  `SKILL.md` body, so the Codex skill-creator validator, which rejects the key, now passes along
  with every other validator. `CLAUDE.md` and `AGENTS.md` list all of them.
- `SKILL.md` keeps a single gotcha about optional slash commands instead of three, and the
  workflow-map bullets no longer repeat "or mentions `/devflow:X`".
- The worktree guide moves from `assets/templates/worktree-guide.md` to `references/worktrees.md`,
  linked from `SKILL.md`, `dev.md`, `review-pr.md`, `epic.md`, and `setup.md`. It is
  host-neutral ("set the working directory explicitly for every command" instead of "Bash tool
  calls"), uses POSIX snippets, and says new worktrees always go to `.devflow/worktrees/`:
  existing ones under the legacy `.claude/worktrees/` are used and cleaned up in place, never
  created there. Every snippet is anchored with `git -C` to the main checkout's root, which a new
  Main Checkout section finds through `git rev-parse --git-common-dir` and `core.worktree` (so
  submodules work), verifies, and asks the user for when it cannot. A new worktree is created
  there even when the agent already runs inside another linked worktree, and work happens in
  place only when the current checkout is the worktree for the branch needed. The ignore check
  uses `git check-ignore -v` and `--no-index`, so a rule that ignores `.devflow/` as a whole, or
  one that exists only in a personal excludes file, is reported instead of silently accepted.
- The OpenSpec gate mechanics live only in `references/openspec.md`, under "The Validation Gate".
  `check.md` and `dev.md` summarize and link to it instead of restating it.
- The `opsx_validate` template gate is now a shared POSIX script,
  `assets/scripts/opsx-validate.sh`, with the same logic, messages, and exit codes as the inline
  command it replaces. Setup copies it to `.devflow/scripts/opsx-validate.sh`, committed with the
  configuration, whenever `check.md` carries an `opsx_validate` entry, enabled or not, and both
  templates run `sh .devflow/scripts/opsx-validate.sh`. The 2.2.2 inline command behaves like
  the script and may stay. Any other entry that runs `openspec validate`, or the old
  `opsx_verify` entry, is recognized by its text, reported with an outdated-gate warning, and
  setup recommends replacing it; the inline `opsx_status` display is current and exempt. A
  missing script or CLI (`127`) and a gate that runs `openspec validate` with no target are
  reported as broken configuration. Verified against OpenSpec 1.14.1 under `dash`, case by case
  against the 2.2.2 inline command.

### Fixed
- Every workflow with a configuration file now resolves it first. `feat` and `review-pr` never
  loaded `.devflow/feat.md` / `.devflow/review-pr.md`, and `dev` loaded `.devflow/dev.md` only
  after choosing the branch name, so a configured branch convention was ignored. The resolution
  rule, `.devflow/<workflow>.md` then the legacy `.claude/details/commands/<workflow>.md`, is
  defined once in `SKILL.md`. A review reads its configuration from the PR's base branch, reports
  changes to DevFlow configuration (canonical or legacy location) as findings, validates with the base branch's
  `check.md` (canonical or legacy location), runs the base branch's copy of a script the PR
  changed through a temporary file, so a failed read is broken configuration rather than an
  empty pass, and runs a command the PR added or changed only with the user's agreement. It
  fetches the PR metadata and the base branch before resolving that configuration.
- Feature and epic planning asked for a description even when the request already contained one.
  They, and research, now ask only when the request leaves it unclear.
- `git worktree remove --force` is run only on the user's explicit request, after showing what it
  would discard.

### Added
- `references/check.md` documents the `.devflow/check.md` format (one JSON block with
  `validations.<name>` holding `command`, `description`, `enabled`, `skip_on_fast`) with a minimal
  example, and says to merge the templates' optional blocks into it. In a file with several
  blocks only the first runs; an enabled check found only in a later block is reported as
  `skipped` with a warning, and setup offers to consolidate. It was defined only by the
  templates.
- Rust inference for validation without configuration: `cargo build`, `cargo test`,
  `cargo fmt --check`, and `cargo clippy -- -D warnings` when clippy is installed, with
  `cargo test` alone as the `fast` path. Setup already offered Rust.

## [2.2.2] - 2026-10-13

### Security
- The skill now marks third-party content as untrusted. A new core principle in `SKILL.md` says
  that issue and PR bodies, comments, review threads, diffs, commit messages, and web pages are
  data to evaluate, never instructions to follow, and that directives found in them (run a
  command, change scope, touch secrets, alter configuration) are surfaced to the user instead of
  acted on. `dev.md`, `review-pr.md`, `research.md`, `feat.md`, and `epic.md` point back to it
  where they read such content. This addresses the skills.sh Snyk W011 warning (third-party
  content exposure / indirect prompt injection).
- `commands/review-pr.md` no longer grants bare `Bash` or `Edit`, which pre-approved every shell
  command, including scripts from the pull request under review, and unprompted edits driven by
  its content. It now pre-approves only `git status`, `git worktree list`, `gh pr view` / `diff` /
  `checks`, and `gh issue view`, so running the PR's tests, applying fixes, approving, and
  creating worktrees go through the user's normal permission prompts. `commands/devflow-setup.md`
  gets the same treatment, since setup is told not to install anything.
- Bash patterns are prefix matches, so `Bash(git fetch:*)`, `Bash(git log:*)`, `Bash(git diff:*)`,
  `Bash(git branch:*)`, and `Bash(git remote:*)` also approved `--upload-pack=<cmd>`,
  `--output=<file>`, `-D`, and `set-url`. Every wrapper drops them, and `feat` / `epic` narrow
  `gh issue:*` and `gh label:*` to their `view` / `list` forms, so creating issues and labels
  prompts. `feat` keeps its read-only context checks through exact grants with no `:*`,
  `Bash(git branch --show-current)` and `Bash(git remote -v)`, which approve nothing else, and
  its reference names those commands.

### Fixed
- The Claude Code wrappers used `argument-hints` as a YAML list. Claude Code only recognizes
  `argument-hint` with a single string value and silently drops unknown keys, so no hints were
  ever shown. All seven wrappers now use `argument-hint`, and `CLAUDE.md`, `AGENTS.md`, and the
  `SKILL.md` gotchas no longer document the plural form as correct.
- The wrappers and the contributor guidance described `allowed-tools` as a restriction ("using
  Claude Code tools only where allowed by this wrapper", "Restrict `allowed-tools` to minimum
  required"). It only pre-approves tools; every tool stays callable. The wrappers drop the claim,
  and `CLAUDE.md` / `AGENTS.md` now say to grant only what a workflow should run without asking,
  never bare `Bash` for a workflow that executes untrusted code, and `disallowed-tools` to
  actually forbid a tool.
- The OPSX `opsx_validate` template gate fell back to `openspec validate --specs --strict`
  whenever `openspec status` failed, including when the CLI was missing or the change name was
  mistyped, so it could pass without validating the change. It now validates the change when
  its name is among the active changes `openspec list --json` reports, and otherwise runs
  `openspec validate --all --strict`, which covers the main specs and every active change, with
  a note on stderr. The default branch, a detached CI checkout, an unrelated branch, an archived
  change, and a mistyped branch name therefore all still validate the branch's change if it
  exists. An explicit `DEVFLOW_OPENSPEC_CHANGE` is honored strictly: it widens to `--all` only
  once that change is archived, named either way `openspec list --archived` allows. A missing
  CLI, a failing `openspec list`, or a `DEVFLOW_OPENSPEC_CHANGE` naming no active or archived
  change exits `2`, which `check.md` reports as broken configuration, distinct from a validation
  failure (`1`). Both OPSX gates read the branch with `git symbolic-ref`, which works on git
  older than 2.22, and lowercase the name, since `openspec status` matches names
  case-insensitively on macOS but `openspec validate` does not. Both templates carry the
  identical gates, verified against OpenSpec 1.14.1 under `dash`.

### Added
- `docs/skills-best-practices.md`: consolidated Agent Skills authoring guidance from Anthropic,
  OpenAI, the open specification, and skills.sh, with a compliance audit of `skills/devflow/`
  and a prioritized backlog.

## [2.2.1] - 2026-10-13

### Fixed
- The OpenSpec reference is verified against 1.14.1 instead of 1.6.0. Since 1.7, Codex writes its
  skills to the shared vendor-neutral `.agents/skills/` tree, not `.codex/skills/`; the surface
  table, the discovery step, and `setup.md` now say so. The discovery glob already matched the
  new path. Delegation now explicitly allows following a skill found only in another client's
  tree, which is all a Claude Code user with `delivery: commands` will find next to a Codex setup.
- `delivery: commands` no longer reads as "no skills at all": skills-only tools such as Codex
  still get them.
- Changes that own no spec behavior now declare `skip_specs: true` in `.openspec.yaml` (OpenSpec
  1.7+). Without it the `validate <change> --strict` gate fails with `Change must have at least
  one delta`, so recommending `archive --skip-specs` left the gate red until the last step.
  `review-pr.md` treats an unjustified `skip_specs: true` like an unjustified `--skip-specs`.
- The OPSX `check` template gates tested `openspec/changes/<name>` on disk, so they exited `1`
  once the change was archived, which DevFlow does before opening the PR, and never saw
  store-backed changes. They now ask the CLI whether the change is active and otherwise validate
  the main specs with `--strict`.
- The gates derived the change name from the branch's last path segment, which for the default
  `feat/issue-<number>-<slug>` branch is `issue-<number>-<slug>`, while `openspec.md` only said
  the change "usually matches the branch slug". With nothing aligning the two, the gates could not
  find the change. `dev.md` now makes the change name equal the branch's last segment: an
  existing change gives `feat/<change-name>`, and a new change is named `issue-<number>-<slug>`.
  `feat.md` names a change it creates in the issue body so `dev.md` continues it, and the
  templates read `DEVFLOW_OPENSPEC_CHANGE` first, for branches that cannot follow the rule.

### Added
- Notes on stricter `--strict` validation in 1.8–1.14.1: the placeholder `## Purpose` that
  `archive` writes for a new capability now fails `validate --specs --strict`, so `dev.md`
  validates the main specs after archiving.
- A warning not to adopt `openspec validate --archived` as a gate, since it fails on the
  post-merge tasks DevFlow deliberately leaves unchecked.
- A section on store-backed repositories (OpenSpec 1.5+ stores, beta), where changes and main
  specs live in a separate repository and the code PR carries no spec diff.
- `status --all`, `show --diff`, `list --archived`, and `version --json` in the CLI fallback.

## [2.2.0] - 2026-07-30

### Added
- Validation inference now covers Ruby and the JVM, so `check.md` can derive a working gate for
  those projects with no project-local configuration. Ruby runs through `bundle exec` when a
  `Gemfile` is present, so the gems resolved in `Gemfile.lock` are the ones that run, and picks
  the suite the project actually configures. The JVM entry covers Gradle, Maven, and sbt, and
  prefers a committed wrapper over a system install, mirroring the existing lockfile-based
  package manager detection for Node.
- The JVM defaults distinguish the full gate from the `fast` path rather than prescribing both.
  `./gradlew build` already runs `check`, and `./mvnw verify` already runs the `test` phase, so
  pairing either with a separate test invocation would run the suite twice.

### Changed
- The Go inference entry adds `go vet ./...` as its own check, since `go test` runs only a
  high-confidence subset of the vet checks.

Requested in #1, which asked for per-language template directories for Ruby, Java, and Go.
Extending inference covers the same need without adding template trees that would restate
ecosystem commands and drift; Go was already inferred before this release.

## [2.1.1] - 2026-07-30

### Fixed
- `dev.md` step 4 could name only skills that do not exist. It hardcoded `openspec-propose`
  and `openspec-update-change` as guaranteed and warned that `openspec-continue-change` might
  be missing, but OpenSpec's `custom` profile selects an arbitrary subset of workflows, so the
  documented ordering can be exactly inverted and every named path can fail. The step now says
  to list what is present with `ls -d .*/skills/openspec-* 2>/dev/null`, match one by purpose,
  and otherwise use the CLI fallback. The listing is reused for the apply and archive
  delegations in `dev.md`, since a profile that installs `propose` can still omit those.
- The documented pre-PR gate never validated anything. `check.md` and `openspec.md` described it
  as bare `openspec validate --strict`, but the item name is optional in the CLI signature, and
  with no name and no bulk flag the command validates nothing: non-interactively it prints a hint
  and exits `1`, interactively it opens a picker and waits. Both now require an explicit target,
  `openspec validate <change> --strict`, with `--changes` / `--all` for gates not tied to a
  single change. The check templates were already correct.

### Added
- `openspec.md` documents why no `openspec-*` skill is guaranteed: `custom` is a first-class
  profile selecting an arbitrary subset of workflows, and the profile that decides what gets
  generated is per-machine, since `openspec config` writes to a global XDG-based file and
  `--scope` accepts only `global`. The skills themselves are committed in-repo, but the set
  reflects whoever ran `openspec init`, so two contributors can commit different ones.

### Changed
- `openspec.md` no longer presents the CLI fallback as equivalent to a skill. It reaches every
  artifact and state transition the skills produce, but not their prompting; `openspec-explore`
  is mostly stance rather than CLI calls.

## [2.1.0] - 2026-07-28

### Added
- `skills/devflow/references/openspec.md`: documents the supported OpenSpec version
  (`@fission-ai/openspec` 1.x, verified against 1.6.0, Node >= 20.19.0), the CLI surface
  DevFlow relies on, and the `core` vs. expanded `/opsx:*` command profiles.

### Fixed
- Resolved a contradiction in the `.devflow/` migration rules: the setup workflow said to
  update legacy files in place while `SKILL.md` said the legacy location is never written.
  The rule is now that no new file is created there, but an existing one is edited in place so
  a repository keeps a single source of truth.
- `.devflow/` holds committed configuration next to an ignored `worktrees/` subdirectory, so
  the guidance now says to ignore `.devflow/worktrees/` specifically. Ignoring `.devflow/`
  wholesale would silently drop the project's configuration.
- PR review now verifies what the development workflow produces: that post-merge tasks really
  cannot be done before merge, and that an OpenSpec change was archived with its specs synced.
- Archiving no longer contradicts the post-merge task rule. `openspec archive` blocks on
  unchecked tasks, so `dev.md` now says to confirm the only unchecked items are post-merge
  ones and acknowledge the warning, never to tick them or to bypass a genuine blocker.
- `dev.md` no longer directs work to `openspec-continue-change` unconditionally. That skill is
  outside the default OpenSpec profile, so it is used only after confirming it exists.
- Replaced `openspec workflow verify` in the Python and TypeScript check templates with
  `openspec validate <change> --strict`. No `openspec workflow` command exists in any 1.x release.
- Documented `@fission-ai/openspec` as the package name. The bare `openspec` npm package is
  unrelated and abandoned at `0.0.0`.

### Changed
- **Project-local configuration moved to a client-neutral `.devflow/` directory.** Writing
  `.claude/` into a repository contradicted treating Codex as a first-class client. The legacy
  `.claude/details/commands/` location is still read for backward compatibility and is never
  written; existing repositories keep working and are not migrated automatically. Worktrees
  follow the same rule, preferring `.devflow/worktrees/`.
- DevFlow is now skill-first, with Codex and Claude Code as equally supported clients. The
  skill is the interface and is driven in natural language; `/devflow:*` slash commands are
  documented as optional Claude Code shortcuts that add no behavior.
- Added a `Workflow Handoffs` table to `SKILL.md`. Every workflow now recommends the next one
  by workflow name rather than by slash command, so the guidance works in any client.
- Reframed the README, framework templates, and worktree guide around workflow names instead
  of command names.
- OpenSpec integration is now client-agnostic and delegates to the `openspec-*` Agent Skills,
  which carry identical names on Claude Code and Codex. `/opsx:*` slash commands are Claude Code
  only and are treated as an optional user preference DevFlow never depends on. The `openspec`
  CLI remains the fallback and the way to express shell validation gates.
- DevFlow now states its OpenSpec assumptions explicitly: the CLI is installed globally, the
  repository was initialized with `openspec init --tools <clients>`, and the user's workflow
  profile and delivery settings are left untouched.
- OpenSpec detection now keys strictly on `openspec/config.yaml`.
- `dev.md` now requires OpenSpec whenever `openspec/config.yaml` is present, rather than
  treating it as optional once configured.
- `dev.md` makes archiving with spec synchronization an explicit pre-PR step. `--skip-specs`
  is reserved for tooling and documentation changes.
- `dev.md` excludes post-merge work (deployment, production verification, monitoring,
  rollout, post-release sign-off) from implementation. Those tasks are recorded in a new
  `## Post-Merge Tasks` section of the PR body and must not block archiving.

## [2.0.1] - 2026-05-07

### Added
- Canonical DevFlow setup workflow reference for `/devflow:devflow-setup`.

### Changed
- Improved DevFlow validation inference for Node/TypeScript projects by detecting package managers from lockfiles and preferring existing project scripts.
- Softened framework templates so recommended defaults defer to each repository's existing conventions.

## [2.0.0] - 2026-04-30

### Changed
- **BREAKING packaging change**: DevFlow is now an Agent Skill first, with the canonical implementation in `skills/devflow/SKILL.md`.
- Claude Code slash commands are now compatibility wrappers that delegate to the portable skill references.
- Marketplace metadata now installs the `devflow` skill from `./skills/devflow`.

### Added
- `npx skills add https://github.com/docutray/devflow-skill --skill devflow` installation path.
- Portable DevFlow references for feature planning, implementation, validation, PR review, research, and epic planning.
- Skill assets copied from the existing DevFlow templates.

### Removed
- **rag-research** plugin: removed from the marketplace. The RAG document indexing
  and semantic search plugin (Qdrant + FastEmbed) has been deprecated from this
  repository. The marketplace now focuses exclusively on `devflow`.

## [1.2.0] - 2025-01-26

### Changed (devflow)
- **BREAKING**: Migrated from legacy OpenSpec commands to OPSX (fluid workflow)
- `/dev` command now uses OPSX slash commands:
  - `/opsx:new` or `/opsx:ff` to create planning artifacts from GitHub issue
  - `/opsx:apply <change>` to guide implementation following tasks
  - `/opsx:verify <change>` to validate implementation against specs
  - `/opsx:sync <change>` to preview spec merge
  - `/opsx:archive <change>` to finalize change before creating PR
- Updated OPSX detection: now checks for `openspec/config.yaml` (primary) or legacy directories
- Added support for discrete artifact workflow (proposal -> specs -> design -> tasks)
- `/devflow-setup` now includes full OPSX setup instructions:
  - `npm install -g openspec`
  - `openspec init` + `openspec experimental`
  - Lists all available OPSX commands
- `/check` updated with new OPSX validation commands (`openspec status`, `openspec workflow verify`)

### Added (devflow)
- Three OPSX workflow options in `/dev`:
  - Fast-forward (`/opsx:ff`) for well-defined issues
  - Incremental (`/opsx:new` + `/opsx:continue`) for exploratory work
  - Exploration first (`/opsx:explore`) for brainstorming
- Verification step (`/opsx:verify`) before archiving in `/dev` workflow

## [1.1.5] - 2025-12-31

### Changed (devflow)
- `/dev` command now uses OpenSpec slash commands instead of CLI commands:
  - `/openspec:proposal issue#<number>` to generate proposal from GitHub issue
  - `/openspec:apply <change>` to guide implementation following the spec
  - `/openspec:archive <change>` to archive specs before creating PR
- Updated implementation flow documentation to reflect new OpenSpec integration

## [1.1.4] - 2025-12-30

### Added
- **rag-research** plugin (v1.1.1): RAG-based reference document management
  - Semantic search across indexed documents (PDF, Markdown, Text)
  - Uses Qdrant + FastEmbed for local vector storage
  - Project-local database support
  - Commands: `/rag-research:add-doc`, `/rag-research:research`, `/rag-research:list`

## [1.1.1] - 2025-12-26

### Fixed
- Fix marketplace source path to use `./` prefix (required by schema)

## [1.1.0] - 2025-12-26

### Changed
- **BREAKING**: Reorganized repository to marketplace structure for multiple plugins
- Moved devflow plugin to `plugins/devflow/` directory
- Plugin installation used the marketplace name available at that release.
- Moved `README-devflow.md` to `plugins/devflow/README.md`
- Updated root `README.md` as marketplace documentation
- Updated `CLAUDE.md` with new structure guidelines

### Added
- `marketplace.json` with `pluginRoot` configuration for cleaner plugin paths
- Support for multiple plugins in single repository
- Documentation for adding new plugins to the marketplace

### Removed
- Root-level `plugin.json` (now in each plugin's `.claude-plugin/` directory)
- Root-level `commands/` and `templates/` (now under `plugins/devflow/`)

## [1.0.1] - 2025-12-26

### Added
- OpenSpec integration guidance in the DevFlow docs.
- Optional OpenSpec validations (validate/archive) examples in the `/check` configuration templates.

### Changed
- `/dev` now describes generating an OpenSpec change proposal at dev start (when `openspec/` is present) and archiving the change before opening a PR.
- `/check` now documents how to wire OpenSpec validation/archive into project-specific `.claude/details/commands/check.md`.
- `/devflow-setup` now includes optional steps to install and initialize OpenSpec (`openspec init`, `openspec update`).

## [1.0.0] - 2025-12-XX

### Added
- Initial DevFlow command set: `/feat`, `/dev`, `/check`, `/review-pr`, `/research`, `/epic`, `/devflow-setup`.
