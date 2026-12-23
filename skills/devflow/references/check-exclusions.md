# Keeping Checks Out Of Worktrees

Use this only when the `find` command in [Worktrees Inside the Checkout](check.md#worktrees-inside-the-checkout) printed a folder, or when setup configures an exclusion.

For `.claude/worktrees`, repeat the option with that path; for Bandit, flake8, and Pylint (`.claude`), add it to the same option after a comma:

| Tool | Add to the command |
|---|---|
| Vitest | `--exclude '.devflow/worktrees/**'` |
| Jest | `--modulePathIgnorePatterns '<rootDir>/.devflow/worktrees/'`, last |
| Mocha, when it searches from the root | `--ignore '.devflow/worktrees/**'` |
| `deno test` | `--ignore=.devflow/worktrees` |
| ESLint | `--ignore-pattern '.devflow/worktrees/**'` |
| Biome | no option: name the source folders instead of `.` |
| Bandit | `./.devflow/worktrees` in the `-x` list |
| flake8, isort | `--extend-exclude .devflow/worktrees`, `--extend-skip .devflow/worktrees` |
| Pylint | `--ignore=.devflow` |

- On the command line, Jest's option replaces the list in the project's configuration, so repeat those values.
- Keep each path relative to the project's root, as above. A pattern that matches `.devflow/worktrees/` anywhere in a path can also exclude everything when the checks run inside a worktree.
- For a package script, pass the option through: `npm run test -- <option>`, or `<pm> run test <option>` with pnpm, Yarn, or Bun, where an extra `--` can disable it. It reaches only the last command of the script, so when the tool is not that one, run the tool directly.
- By default, pytest, mypy, Ruff, Black, Prettier, `tsc`, `node --test`, RuboCop, and the Go and Cargo commands stay out of these folders. A project setting can change that, such as a custom `norecursedirs` or `respect-gitignore = false`.
- For any other tool that searches for files, find its own option, or give it the project's source folders. Listing first shows what it would run: `vitest list --filesOnly`, `jest --listTests`.
