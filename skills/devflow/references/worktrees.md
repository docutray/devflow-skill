# Git Worktrees

Use this when a DevFlow workflow runs in an isolated worktree, for example when the user asks to implement an issue or review a PR "in a worktree", or when the workspace has uncommitted changes and [core principle 4](../SKILL.md#core-principles) calls for one.

## Location

Create worktrees under `.devflow/worktrees/` in the main checkout's root (see [Main Checkout](#main-checkout)), one directory per branch. Its name is the branch's, with every character other than letters, digits, `.`, `_`, and `-` replaced by a hyphen:

| Branch | Worktree directory |
|---|---|
| `feat/issue-123-auth` | `.devflow/worktrees/feat-issue-123-auth` |
| `epic/oauth-integration` | `.devflow/worktrees/epic-oauth-integration` |
| PR #45 review | `.devflow/worktrees/review-pr-45` |

`.claude/worktrees/` is the legacy root. Keep working in, and clean up, worktrees that already exist there, but never create a new one there.

## Main Checkout

Run the ignore check, any `.gitignore` edit, and every `git worktree add` from the main checkout's root, never from inside another linked worktree, whose branch must not pick up unrelated changes. This prints that root from any directory, including linked worktrees and submodules:

```bash
common=$(cd "$(git rev-parse --git-common-dir)" && pwd)
root=$(cd "$common" && cd "$(git config --file config core.worktree || echo ..)" && pwd)
if [ "$(cd "$root" && cd "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd)" = "$common" ]; then echo "$root"; else echo "main checkout not found" >&2; fi
```

If it reports `main checkout not found`, as with a repository created with `--separate-git-dir`, ask the user where the main checkout is rather than guessing. When no one can answer, use the calling workflow's fallback if it has one, or stop and report it.

## Ignore Rule

The worktree root must be ignored before the first worktree is created. Ignore the `worktrees` subdirectory only: `.devflow/` also holds the project's committed DevFlow configuration and scripts, so ignoring `.devflow/` as a whole would silently drop them from version control.

```bash
git -C '<root>' check-ignore -v .devflow/worktrees/x   # prints source:line:pattern of the matching rule, if any
git -C '<root>' check-ignore -q --no-index .devflow/check.md && echo "the DevFlow configuration is ignored"
```

- No output from the first command: append the rule, `printf '\n# DevFlow worktrees\n.devflow/worktrees/\n' >> '<root>/.gitignore'`, and tell the user the `.gitignore` change is theirs to commit.
- A match that is not the repository's own `.gitignore`, such as a global excludes file, protects only this machine: add the rule to `.gitignore` as well so collaborators get it.
- If the second command prints its warning, a broader rule such as `.devflow/` hides the configuration. Tell the user which rule it is and propose narrowing it to `.devflow/worktrees/`; do not rewrite their ignore file without agreement.

## Create

Work in place only when the current checkout already is the worktree for the branch you need (`git branch --show-current` names it). Otherwise create a new one, even from inside another linked worktree, whose unrelated work must not be disturbed. From the main checkout's root:

```bash
git -C '<root>' fetch origin
# New branch from the base branch, not tracking it
git -C '<root>' worktree add --no-track '<root>/.devflow/worktrees/<sanitized-branch>' -b '<branch>' 'origin/<base-branch>'
# Existing branch
git -C '<root>' worktree add '<root>/.devflow/worktrees/<sanitized-branch>' '<existing-branch>'
```

Keep `--no-track` on a new branch. Without it the branch tracks `origin/<base-branch>`, so a bare `git push` refuses to push, or with `push.default=upstream` pushes the work onto the base branch. Push the new branch the first time with `git push -u origin '<branch>'`.

A PR under review gets a detached worktree at the reviewed commit instead, so it works for forks and never competes with a branch checked out elsewhere. For a fork, a bot's PR, or a PR of unknown origin, it exists only after the user agrees, as [review-pr.md](review-pr.md) describes. Create it with the command given there, which runs without hook scripts; the worktrees of [the user's own work](../SKILL.md#core-principles) keep theirs.

`<root>` is the absolute path the Main Checkout snippet printed. Substitute it literally; a shell variable does not survive from one command to the next.

A branch can be checked out in only one worktree at a time; `git worktree list` shows where it is.

## Work Inside

**For a PR review worktree**, add the two `-c` options from [review-pr.md](review-pr.md#review-worktree) to every git command here, and run git only from that worktree's root or `<root>`.

Whether the working directory carries over from one command to the next depends on the client, so never rely on it. Set the working directory explicitly for every command that must run in the worktree, either through the client's working-directory option or with a `cd` in a subshell. Without the parentheses, some clients stay in the worktree afterwards, and it cannot be removed cleanly. When more than one command follows the `cd`, write `|| exit 1;` after it: `&&` guards only the first one, and the others would run in the caller's folder if the worktree is missing:

```bash
(cd '<root>/.devflow/worktrees/feat-issue-123-auth' && npm run test)
(cd '<root>/.devflow/worktrees/feat-issue-123-auth' || exit 1; npm ci && npm run test)
git -C '<root>/.devflow/worktrees/feat-issue-123-auth' status --short
```

Each worktree needs its own dependency installation. Use the install command from the project's `dev.md` configuration (see [Configuration](../SKILL.md#configuration)), or the project's usual one, such as `npm ci`, `uv sync`, or `go mod download`. Copy untracked local files such as `.env` from the main checkout only when the project needs them to run, and never into the review worktree of a fork, a bot's PR, or a PR of unknown origin.

## Clean Up

**For a PR review worktree**, add the two `-c` options from [review-pr.md](review-pr.md#review-worktree) to every git command here, and run git only from that worktree's root or `<root>`.

After the PR is merged or the work is abandoned, find the worktree with `git -C '<root>' worktree list`.

### Before Every Removal

`git worktree remove` deletes ignored files, and commits that are on no branch, without a word. Look first:

```bash
git -C '<path>' status --porcelain --ignored --untracked-files=normal
git -C '<path>' log --oneline HEAD --not --branches --tags --remotes
git -C '<path>' reflog --format=%H | git -C '<path>' log --oneline --stdin --not --branches --tags --remotes
```

- **Lines that start with `!!`** are ignored files. What an install, a build, or a test run creates again does not count: `node_modules/`, `.venv/`, `dist/`, `target/`, caches, coverage, logs. An environment file, a database, a key, notes, or anything you cannot place does count, unless `cmp '<path>/<file>' '<root>/<file>'` shows that the main checkout has the same file. For a folder you do not recognize, look at what it holds.
- **Any other line** of `status` is uncommitted work.
- **Any line of the first `log`** is a commit that only this worktree has.
- **A line that only the second `log` prints** is a commit that was here before. Usually an amend or a rebase replaced it, so it does not keep the worktree. The removal still loses the way to find it: name these ids in your answer, and that `git branch '<name>' <id>` brings one back until git cleans it up.

For a PR review worktree, which is always detached, use the check in [Review Worktree](review-pr.md#review-worktree) instead of the two `log` commands. Edits to files marked `skip-worktree` or `assume-unchanged` do not show in `status`.

When something counts, leave the worktree in place, and name it in your answer together with what it holds. Otherwise remove it:

```bash
git -C '<root>' worktree remove '<path>'
```

When git refuses, do not override that on your own: show the user what would be lost and run `git worktree remove --force '<path>'` only when they explicitly ask for it, after seeing that list. When git lists a worktree whose folder does not exist, ask the user, because the folder may have been moved: with `git -C '<root>' worktree repair '<new path>'` git finds it again. Run `git -C '<root>' worktree prune` only when the user confirms that every missing folder was deleted. It drops the record of all of them, and with it the commits that only they have.
