# Development Workflow - TypeScript/Node.js

Example `.devflow/dev.md`. Keep only what applies, and replace each `<slot>` with the project's own value.

## Environment Setup

Install dependencies with the line for the project's package manager:

```bash
npm ci
pnpm install --frozen-lockfile
yarn install --immutable         # Yarn 2+ (yarn.lock contains __metadata:)
yarn install --frozen-lockfile   # Yarn 1, which ignores --immutable and rewrites a drifted lockfile
bun ci
```

Then prepare local files and generated code:

```bash
cp .env.example .env   # only when .env does not exist yet
npm run <codegen or migration script>
```

## Development Commands

```bash
# Development server
npm run dev

# Focused tests while implementing: one file, one run
npm exec --no -- vitest run <path/to/file.test.ts> --exclude '.devflow/worktrees/**'

# One workspace of a monorepo
npm run test --workspace=<name>
```

Full validation before a PR is configured in `check.md`.

## Conventions

- **Branch naming**: `<type>/issue-<number>-<slug>`, for example `feat/issue-123-user-authentication`
- **Base branch**: `<branch>`. Delete this line when it is the repository default.
- **Commit messages**: Conventional Commits, for example `fix: resolve login redirect issue`
- **Pull requests**: `<title format, required sections, reviewers, or labels>`

## Project Gotchas

- `<what a newcomer would get wrong, such as generated files, required services, or slow suites>`
