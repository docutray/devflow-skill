# Development Workflow - Python

Example `.devflow/dev.md`. Keep only what applies, and replace each `<slot>` with the project's own value.

## Environment Setup

Install dependencies with the line for the project's tool. Each creates the environment when it is missing:

```bash
uv sync --locked
poetry sync
pdm sync
python3 -m venv .venv && .venv/bin/python -m pip install -r requirements-dev.txt
```

Then prepare local files and the database:

```bash
cp .env.example .env   # only when .env does not exist yet
uv run --no-sync <migration command>
```

## Development Commands

With another tool, replace the `uv run --no-sync` prefix by `poetry run`, `pdm run`, or `.venv/bin/python -m`. Do not rely on `source`, which some shells, such as dash, do not have.

```bash
# Development server
uv run --no-sync <server command>

# Focused tests while implementing: one file or one test
uv run --no-sync pytest <tests/test_file.py>::<test_name>
```

Full validation before a PR is configured in `check.md`.

## Conventions

- **Branch naming**: `<type>/issue-<number>-<slug>`, for example `feat/issue-123-user-authentication`
- **Base branch**: `<branch>`. Delete this line when it is the repository default.
- **Commit messages**: Conventional Commits, for example `fix: resolve login redirect issue`
- **Pull requests**: `<title format, required sections, reviewers, or labels>`

## Project Gotchas

- `<what a newcomer would get wrong, such as generated files, required services, or slow suites>`
