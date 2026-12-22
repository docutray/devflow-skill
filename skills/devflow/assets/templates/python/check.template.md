# DevFlow Validation Configuration - Python

Example `.devflow/check.md` for a uv project that uses ruff and mypy. Replace each command with the project's own task or CI command, and keep flake8, black, or isort when those are what it configures.

## Validation Configuration

```json
{
  "validations": {
    "tests": {
      "command": "uv run --no-sync pytest",
      "description": "Pytest test suite",
      "enabled": true
    },
    "lint": {
      "command": "uv run --no-sync ruff check --no-fix --no-fix-only .",
      "description": "Ruff lint",
      "enabled": true
    },
    "format": {
      "command": "uv run --no-sync ruff format --check .",
      "description": "Ruff format check",
      "enabled": true
    },
    "typecheck": {
      "command": "uv run --no-sync mypy .",
      "description": "Type checking with mypy",
      "enabled": true
    }
  }
}
```

## Virtual Environment

`uv run --no-sync` neither installs packages nor touches `uv.lock`, so create the environment first with the install command in `dev.md`. With another tool, replace the `uv run --no-sync` prefix:

- Poetry: `poetry run pytest`
- PDM: `pdm run pytest`
- venv and pip: `.venv/bin/python -m pytest`, or `venv/bin/python` when that is the directory the project uses

## Ruff

Keep `--no-fix --no-fix-only`: with `fix = true` or `fix-only = true` in the project's Ruff settings, `ruff check` rewrites the files and can still exit `0`.

## Worktrees

DevFlow keeps its worktrees in `.devflow/worktrees/`. pytest, Ruff, Black, and mypy skip that folder by default; bandit, flake8, isort, and Pylint need an exclusion. Keep the one in the `security` entry below, and add `--extend-exclude .devflow/worktrees` to flake8, `--extend-skip .devflow/worktrees` to isort, or `--ignore=.devflow` to Pylint.

## Shell

Do not activate the environment with `source`: check commands may run under a POSIX `sh` such as dash, which has no `source`.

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
    "migrations": {
      "command": "uv run --no-sync python manage.py makemigrations --check --dry-run",
      "description": "Django: check for missing migrations",
      "enabled": false
    },
    "coverage": {
      "command": "uv run --no-sync pytest --cov",
      "description": "Tests with coverage report (requires pytest-cov)",
      "enabled": false,
      "skip_on_fast": true
    },
    "security": {
      "command": "uv run --no-sync bandit -r . -ll -x ./.venv,./.devflow/worktrees,./.claude/worktrees",
      "description": "Security vulnerability scan",
      "enabled": false,
      "skip_on_fast": true
    },
    "complexity": {
      "command": "uv run --no-sync radon cc . -a -e '.venv/*'",
      "description": "Code complexity analysis",
      "enabled": false
    },
    "dependencies": {
      "command": "uv run --no-sync pip-audit",
      "description": "Dependency vulnerability audit",
      "enabled": false,
      "skip_on_fast": true
    }
  }
}
```

A Django project that does not use pytest runs its tests with `uv run --no-sync python manage.py test`.
