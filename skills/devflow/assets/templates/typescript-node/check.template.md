# DevFlow Validation Configuration - TypeScript/Node.js

Example `.devflow/check.md` for an npm project. Replace each command with the project's own script or CI command, translated to its package manager. No command here installs anything: `npm exec --no --` runs only what the project already has.

## Validation Configuration

```json
{
  "validations": {
    "tests": {
      "command": "npm run test",
      "description": "Test suite",
      "enabled": true
    },
    "lint": {
      "command": "npm run lint",
      "description": "ESLint code quality validation",
      "enabled": true
    },
    "typecheck": {
      "command": "npm exec --no -- tsc --noEmit",
      "description": "TypeScript validation; prefer the project's typecheck script when it has one",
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

## Notes

- **One-shot tests**: the test command must exit. When the `test` script is a bare `vitest`, which watches on a TTY, use `npm exec --no -- vitest run`.
- **No fixes**: a check must not rewrite files. When the `lint` script contains `--fix`, use the linter without it, such as `npm exec --no -- eslint .`.
- **Worktrees**: DevFlow keeps its worktrees in `.devflow/worktrees/`, and Vitest, Jest, ESLint, and Biome search it unless told otherwise. Prefer the permanent setting in the tool's own configuration, with the user's agreement: `test.exclude: [...configDefaults.exclude, '.devflow/worktrees/**']` in Vitest, `modulePathIgnorePatterns: ['<rootDir>/.devflow/worktrees/']` in Jest, `globalIgnores(['.devflow/worktrees/'])` in ESLint, or `!.devflow/worktrees` in Biome's `files.includes`. Without it, pass the option in the command, such as `npm run test -- --exclude '.devflow/worktrees/**'` for Vitest or `npm run lint -- --ignore-pattern '.devflow/worktrees/**'` for ESLint.
- **Project references**: when `tsconfig.json` has `references`, use `npm exec --no -- tsc -b --noEmit` (TypeScript 5.6 or later). Plain `tsc --noEmit` can pass there without checking the referenced projects. If it prints TS6310, which happens when a project with files of its own also has references, disable this entry and rely on a build script that type-checks.
- **Vue, Svelte, and Astro**: `tsc` does not check `.vue`, `.svelte`, or `.astro` files. Replace it with the project's own checker: `vue-tsc --noEmit`, `svelte-check`, or `astro check`, through `npm exec --no --`.
- **ESLint and TypeScript versions**: typescript-eslint 8.77 requires TypeScript below 6.1.0, so it does not install beside TypeScript 7. ESLint 10 dropped `.eslintrc` files.

## Additional Validations

Merge the entries the project needs into the block above:

```json
{
  "validations": {
    "...": "...",
    "opsx_status": {
      "command": "CHANGE=$(printf '%s' \"${DEVFLOW_OPENSPEC_CHANGE:-$(git symbolic-ref --quiet --short HEAD 2>/dev/null | sed 's|.*/||')}\" | tr '[:upper:]' '[:lower:]'); if [ -n \"$CHANGE\" ] && openspec status --change \"$CHANGE\" --json >/dev/null 2>&1; then openspec status --change \"$CHANGE\"; else echo \"No active OpenSpec change named ${CHANGE:-<detached HEAD>}\"; fi",
      "description": "OPSX: check current change status",
      "enabled": false
    },
    "opsx_validate": {
      "command": "sh .devflow/scripts/opsx-validate.sh",
      "description": "OPSX: validate the branch's change, only the main specs once it is archived, or the main specs and every active change when the branch names none; exits 2 on broken configuration (pre-PR gate; runs the script setup copies into .devflow/scripts/)",
      "enabled": false
    },
    "coverage": {
      "command": "npm exec --no -- vitest run --coverage --exclude '.devflow/worktrees/**'",
      "description": "Tests with coverage report",
      "enabled": false,
      "skip_on_fast": true
    },
    "format": {
      "command": "npm run format:check",
      "description": "Prettier format validation",
      "enabled": false
    },
    "audit": {
      "command": "npm audit --audit-level=high",
      "description": "Security audit",
      "enabled": false,
      "skip_on_fast": true
    }
  }
}
```

## Monorepos

- npm workspaces: `npm run test --workspaces --if-present` runs every package, and `npm run test --workspace=<name>` runs one. npm has no `--filter`.
- pnpm: `pnpm --config.verify-deps-before-run=error -r run test` runs every package, and `--filter <name>` instead of `-r` runs one. Without that setting, pnpm may install when `node_modules` is stale.
- Turborepo or Nx: prefer the root scripts that call them. Otherwise use `npm exec --no -- turbo run test` or `npm exec --no -- nx run-many -t test`.
