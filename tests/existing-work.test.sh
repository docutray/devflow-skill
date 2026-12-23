#!/bin/bash
# Tests of skills/devflow/assets/scripts/existing-work.sh with real git, local
# repositories, and a fake gh. Needs git, jq, and dash. It uses no network, no
# model, and no real account.
#
#   bash tests/existing-work.test.sh            every case, then every rule taken out
#   bash tests/existing-work.test.sh --quick    the same without the failures_ cases
#   bash tests/existing-work.test.sh <case>...  only these cases, with their output
#
# JOBS=<number> says how many run at a time: by default, one less than there are cores.
# SH=<shell> runs the script under another shell than dash.
#
# "Taken out" means: the script is copied without one rule, and the case that
# rule is for must then fail. Otherwise the case proves nothing.

set -u
SCRIPT=${SCRIPT:-$(cd "$(dirname "$0")/.." && pwd)/skills/devflow/assets/scripts/existing-work.sh}
SH=${SH:-dash}
ROOT=$(mktemp -d) || exit 1
trap 'rm -rf "$ROOT"' EXIT
export HOME="$ROOT/home" GIT_CONFIG_GLOBAL="$ROOT/gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_EDITOR=true
unset GIT_DIR GIT_WORK_TREE GIT_COMMITTER_DATE GIT_AUTHOR_DATE DEVFLOW_PR_LIMIT
mkdir -p "$HOME" "$ROOT/bin"
git config --global user.name Same; git config --global user.email same@example.invalid   # the stranger's too
git config --global init.defaultBranch main; git config --global advice.detachedHead false

cat > "$ROOT/bin/gh" <<'EOF'
#!/bin/bash
# Fake gh: the user is "me", the repository acme/app, and $FAKE/prs.json its pull requests
[ -z "${NO_GH:-}" ] || exit 127
filter=.; limit=1000; args=("$@")
for i in "${!args[@]}"; do case ${args[i]} in --jq) filter=${args[i+1]} ;; --limit) limit=${args[i+1]} ;; esac; done
case "$1 $2" in
    "api user") echo '{"login":"me"}' ;;
    "repo view") echo '{"nameWithOwner":"Acme/App","defaultBranchRef":{"name":"main"}}' ;;
    "pr list") jq ".[:$limit]" "$FAKE/prs.json" ;;
    "pr view") jq ".[] | select(.number == $3)" "$FAKE/prs.json" ;;
    "issue view") echo "{\"state\":\"$(cat "$FAKE/issue")\"}" ;;
    *) exit 1 ;;
esac | jq -r "$filter"
EOF
chmod +x "$ROOT/bin/gh"

# --------------------------------------------------------------------- helpers

commit() { echo "$2" >> "$1"; git add -A; git commit -qm "$2"; }
past() { GIT_COMMITTER_DATE='2026-01-02T03:04:05Z' GIT_AUTHOR_DATE='2026-01-02T03:04:05Z' "$@"; }
B=feat/issue-12-export

setup() { # a base repository, the user's clone (the current folder), and the stranger's
    D=$(mktemp -d "$ROOT/case.XXXX"); export FAKE="$D"; echo '[]' > "$D/prs.json"; echo OPEN > "$D/issue"
    mkdir -p "$D/acme" "$D/me" "$D/other"
    git init -q --bare "$D/acme/app.git"; git init -q "$D/app"; cd "$D/app" || exit 1
    echo .devflow/worktrees/ > .gitignore; past commit a base; git remote add origin "$D/acme/app.git"; git push -qu origin main
    git clone -q "$D/acme/app.git" "$D/str"
}
stranger() { ( cd "$D/str" && git fetch -q origin && past "$@" ); }
theirs() { # two commits of the stranger, as pull request 45: from the base, or on top of $1
    stranger eval "git switch -q --detach ${1:-origin/main}; commit f s1; commit f s2; git push -q origin HEAD:refs/pull/45/head"
    X=$(git -C "$D/str" rev-parse HEAD); X1=$(git -C "$D/str" rev-parse HEAD~1)
}
moved_on() { stranger eval "git switch -q --detach origin/main; commit f s3; git push -qf origin HEAD:refs/pull/45/head"; }
# pr <number> <state> <author> <bot> <head owner> <head branch> <commit> [body] [base]
pr() {
    jq --argjson n "$1" --arg s "$2" --arg a "$3" --argjson b "$4" --arg o "$5" --arg h "$6" --arg c "$7" --arg body "${8:-Closes #12}" --arg base "${9:-main}" \
        '. + [{number:$n, state:$s, author:{login:$a, is_bot:$b}, isCrossRepository:($o != "Acme"), headRepository:{name:"App"},
          headRepositoryOwner:{login:$o}, headRefName:$h, headRefOid:$c, baseRefName:$base, body:$body,
          closingIssuesReferences:(if $body == "Closes #12" then [{number:12, url:"https://github.com/Acme/App/issues/12"}] else [] end)}]' \
        "$D/prs.json" > "$D/prs.new" && mv "$D/prs.new" "$D/prs.json"
}
own() { git switch -q -c "$B" main; commit x w1; commit y w2; }          # the user's branch, in the main checkout
worktree() { git worktree add -q --no-track -b "$B" ".devflow/worktrees/w" origin/main; W=$D/app/.devflow/worktrees/w; }
own_pr() { own; git push -q origin "$B"; git push -q origin "$B:refs/pull/7/head"; pr 7 OPEN me false Acme "$B" "$(git rev-parse "$B")"; }

run() { OUT=$(PATH="${FIRST:-}$ROOT/bin:$PATH" "$SH" "$SCRIPT" "$@" 2>"$D/err"); RC=$?; [ -z "${SHOW:-}" ] || { printf '%s\n' "$OUT"; cat "$D/err"; }; }
fail() { echo "    $*"; BAD=1; [ -z "${QUICK:-}" ] || exit 1; } # a proof needs only the first one
result() { # the last line, and the only result line
    [ "$RC" = 0 ] || fail "exit $RC: $(tail -n 1 "$D/err")"
    [ "$(printf '%s\n' "$OUT" | tail -n 1)" = "result: $1" ] || fail "expected 'result: $1', got '$(printf '%s\n' "$OUT" | tail -n 1)'"
    [ "$(printf '%s\n' "$OUT" | grep -c '^result:')" = 1 ] || fail "more than one result line"
    [ ! -s "$D/err" ] || fail "stderr: $(head -n 2 "$D/err")"
}
shows() { printf '%s\n' "$OUT" | grep -Eq -- "$1" || fail "no line matches: $1"; }
hides() { ! printf '%s\n' "$OUT" | grep -Eq -- "$1" || fail "a line matches: $1"; }
i12() { run --issue 12; }

# ------------------------------------------------- the user's own: no question

own_plain() { own; i12; result "continue $B"; }
own_worktree() { worktree; (cd "$W" && commit x w1); i12; result "continue $B"; }
own_rebased() { own; git switch -q main; commit m m1; git push -q origin main; git switch -q "$B"; past true; git rebase -q main; git commit -q --amend -m w2b; i12; result "continue $B"; }
own_base_merged() { own; git switch -q main; commit m m1; git push -q origin main; git switch -q "$B"; git merge -q --no-edit main; i12; result "continue $B"; }
own_pulled_back() { own; git push -q origin "$B"; git reset -q --hard HEAD~1; git pull -q --ff-only origin "$B"; i12; result "continue $B"; shows 'ahead: 0'; }
own_tracks_main() { git switch -q -c "$B" --track origin/main; commit x w1; git push -q origin "$B"; git switch -q main; commit m m1; git push -q origin main; i12; result "continue $B"; hides 'behind: 1'; }
own_rebase_edit() { own; git switch -q main; commit m m1; git push -q origin main; git switch -q "$B"; GIT_SEQUENCE_EDITOR="sed -i.bak '1s/^pick/reword/;2s/^pick/edit/'" git rebase -q -i main > /dev/null 2>&1; echo e > e; git add e; git rebase --continue > /dev/null 2>&1; i12; result "continue $B"; }
own_conflicts() {
    own; echo mine > f; git add .; git commit -qm f; git switch -q main; echo main > f; git add .; git commit -qm m; git push -q origin main; git switch -q "$B"
    git merge main > /dev/null 2>&1; echo both > f; git add f; git commit -qm merged; i12; result "continue $B"
}
own_slow_hook() { own; mkdir ../hooks; printf '#!/bin/sh\nsleep 2\n' > ../hooks/prepare-commit-msg; chmod +x ../hooks/*; git config core.hooksPath "$D/hooks"; commit z slow; git config --unset core.hooksPath; i12; result "continue $B"; }
picked_on_purpose() { theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; git cherry-pick "$X1" > /dev/null; i12; result "continue $B"; }

# --------------------------- ordinary setups: the user's own work, no question

# git worktree list names the git folder of these main checkouts, and not the folder with the files
submodule() { # in a submodule
    git init -q "$D/super"; cd "$D/super" || exit 1; git -c protocol.file.allow=always submodule --quiet add "$D/acme/app.git" sub; cd sub || exit 1
}
in_submodule() { submodule; own; i12; result "continue $B"; shows '^  checkout: .*/super/sub$'; mkdir -p x; cd x; i12; result "continue $B"; shows '^  checkout: .*/super/sub$'; }
submodule_worktree() { submodule; W=$PWD/.devflow/worktrees/w; git worktree add -q --no-track -b "$B" "$W" origin/main; (cd "$W" && commit x w1); echo n > "$W/new"; i12; result "continue-with-changes $B"; cd "$W"; i12; result "continue-with-changes $B"; }
submodule_review() { submodule; W=$PWD/.devflow/worktrees/review-pr-12; git worktree add -q --no-track -b "$B" "$W" origin/main; (cd "$W" && commit x w1); i12; result "busy $B"; shows 'this is a review worktree'; }
separate_git_dir() { # from a linked worktree, nothing tells where the main checkout is
    git clone -q --separate-git-dir "$D/git" "$D/acme/app.git" "$D/sep"; cd "$D/sep" || exit 1; own; i12; result "continue $B"; shows '^  checkout: .*/sep$'
    git worktree add -q -b other "$D/linked" origin/main; i12; result "continue $B"; cd "$D/linked"; i12; result unknown; shows '^reason: the main checkout cannot be found'
    ln -s "$D" "$D/link"; rm "$D/git/worktrees/linked/gitdir"; echo "$D/link/linked/.git" > "$D/git/worktrees/linked/gitdir"; i12; result unknown # the same folder under another name
}
bare_main() { git clone -q --bare "$D/acme/app.git" "$D/bare.git"; cd "$D/bare.git"; git remote set-url origin "$D/acme/app.git"; git config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'; git fetch -q; git worktree add -q --no-track -b "$B" "$D/w" origin/main; cd "$D/w"; commit x w1; i12; result "continue $B"; shows '^  checkout: .*/w$'; }
remote_without_url() { # such as a remote.upstream.fetch in the user's global configuration
    own; cp "$GIT_CONFIG_GLOBAL" "$D/global"; export GIT_CONFIG_GLOBAL="$D/global"; git config --global remote.upstream.fetch '+refs/heads/*:refs/remotes/upstream/*'; i12; result "continue $B"; export NO_GH=1; i12; result "unknown $B"; shows '^base: origin/main'; unset NO_GH
}
linked_elsewhere() { git worktree add -q --no-track -b "$B" "$D/elsewhere" origin/main; cd "$D/elsewhere" || exit 1; commit x w1; i12; result "continue $B"; shows '^  checkout: .*/elsewhere$'; cd "$D/app" || exit 1; i12; result "continue $B"; }
fork_clone() { # origin is the user's fork, upstream the base repository
    git init -q --bare "$D/me/app.git"; git remote rename origin upstream; git remote add origin "$D/me/app.git"; git push -q origin main; own; i12; result "continue $B"
    git push -qu origin "$B"; i12; result "continue $B"; shows '^base: upstream/main'; commit z w3; i12; result "continue $B"; shows '^  ahead: 1$'
    git push -q origin "$B"; git push -q upstream "$B:refs/pull/7/head"; pr 7 OPEN me false me "$B" "$(git rev-parse HEAD)"; i12; result 'continue 7'; shows "^  push: origin HEAD:refs/heads/$B$"
}
small_clones() { # a clone of one branch, or without the history
    commit a base2; git push -q origin main; stranger git push -q origin origin/main:refs/heads/develop
    for o in --single-branch '--depth 1' '--depth 1 --no-single-branch'; do
        cd "$D" || exit 1; rm -rf small; git --git-dir="$D/acme/app.git" update-ref -d "refs/heads/$B"; git clone -q $o "file://$D/acme/app.git" "$D/small" 2> /dev/null; cd "$D/small" || exit 1; git switch -q -c "$B"; commit x "w $o"; i12; result "continue $B"
        git push -qfu origin "$B"; i12; result "continue $B"; stranger eval 'git switch -q --detach origin/main; commit m m1; git push -q origin HEAD:main'; i12; result "continue $B"
    done
}
base_cut_off() { # the clone no longer has what connects the branch with the base
    git clone -q --depth 1 "file://$D/acme/app.git" "$D/small"; cd "$D/small" || exit 1; git switch -q -c "$B"; commit x w1; stranger eval 'git switch -q --detach origin/main; commit m m1; git push -q origin HEAD:main'
    git fetch -q --depth 1 origin; i12; result "ask-owner $B"; shows 'which is not on the base'; git fetch -q --unshallow origin; i12; result "continue $B"
}
base_not_fetched() { # nobody can branch from it either
    stranger git push -q origin origin/main:refs/heads/develop; git clone -q --single-branch "file://$D/acme/app.git" "$D/small"; cd "$D/small" || exit 1; git switch -q -c "$B"; commit x w1; run --issue 12 --base develop; result unknown; shows '^reason: refs/remotes/origin/develop is not what origin has'
}
odd_path() {
    p="$D/mi proyecto ñandú 日本 & co"; git clone -q "$D/acme/app.git" "$p"; cd "$p" || exit 1; own; i12; result "continue $B"; shows "^  checkout: .*/mi proyecto ñandú 日本 & co$"
    git switch -q main; git worktree add -q .devflow/worktrees/w "$B"; echo n > .devflow/worktrees/w/new; i12; result "continue-with-changes $B"; mkdir "$D/ü b"; git worktree move .devflow/worktrees/w "$D/ü b/w"; rm "$D/ü b/w/new"; i12; result "continue $B"
}
short_urls() { # insteadOf, and a host that only the SSH configuration knows
    own_pr; git config "url.$D/.insteadOf" work:; git remote set-url origin work:acme/app.git; i12; result 'continue 7'; git config --unset "url.$D/.insteadOf"
    printf '#!/bin/sh\nfor c; do :; done\ncd "%s" && eval "$(printf %%s "$c" | sed "s|\\([^a-z]\\)/|\\1|")"\n' "$D" > "$D/ssh"; chmod +x "$D/ssh"; git config core.sshCommand "$D/ssh"; git config ssh.variant simple
    for u in git@gh-work:acme/app.git gh-work:acme/app ssh://git@gh-work/acme/app.git; do git remote set-url origin "$u"; i12; result 'continue 7'; done
}
remote_named_like_branch() { # a branch does not belong to the issue because a remote has its name
    git remote add staging "$D/acme/app.git"; git remote add production "$D/acme/app.git"; stranger git push -q origin origin/main:refs/heads/production; stranger eval 'git switch -q --detach origin/main; commit p s1; git push -q origin HEAD:production'
    git switch -q -c staging main; commit x w1; i12; result none; hides candidate; own; i12; result "continue $B"; hides 'candidate.*staging'; run --branch staging; result 'continue staging'
}
usual_settings() { # of people who use git every day
    own_pr; cp "$GIT_CONFIG_GLOBAL" "$D/global"; export GIT_CONFIG_GLOBAL="$D/global"
    for s in 'pull.rebase true' 'fetch.prune true' 'push.autoSetupRemote true' 'push.default current' 'rerere.enabled true' 'rebase.autoStash true' 'rebase.updateRefs true' 'merge.conflictStyle zdiff3' 'diff.algorithm histogram' 'core.autocrlf input' 'core.untrackedCache true' \
        'core.excludesFile ~/.ignore' 'init.defaultBranch trunk' 'branch.autoSetupRebase always' 'commit.verbose true' 'log.date iso' 'column.ui auto' 'fetch.writeCommitGraph true' 'feature.manyFiles true' 'url.git@github.com:.pushInsteadOf https://github.com/' 'remote.pushDefault origin' 'branch.other.remote upstream'; do
        git config --global ${s%% *} "${s#* }"; done
    i12; result 'continue 7'; commit z w3; i12; result 'continue 7'; shows '^  ahead: 1$'
}

# Work of <age of w1> and <age of w2> days, and the cleanup that drops old reflog entries
aged() {
    past_days() { d=$(($(date +%s) - $1 * 86400)); shift; GIT_COMMITTER_DATE="$d +0000" GIT_AUTHOR_DATE="$d +0000" "$@"; }
    past_days "$1" git switch -q -c "$B" main; past_days "$1" commit x w1; past_days "$2" commit y w2; git switch -q main; git gc -q
}
own_25_days() { aged 25 25; i12; result "continue $B"; }
own_80_days() { # with the limits that git documents as its defaults. Without them, git 2.56.1 drops everything after 30 days
    git config gc.reflogExpire 90.days; git config gc.reflogExpireUnreachable 30.days; aged 80 80; i12; result "continue $B"
}
own_split() { # one commit split in two: nothing tells it from a commit that somebody else added before the rebase
    git switch -q -c "$B" main; echo 1 > x; echo 1 > y; git add x y; git commit -qm both; GIT_SEQUENCE_EDITOR="sed -i.bak 's/^pick/edit/'" git rebase -q -i main > /dev/null 2>&1
    git reset -q HEAD~1; git add x; git commit -qm x; git add y; git commit -qm y; git rebase --continue > /dev/null 2>&1; i12; result "ask-owner $B"; shows 'a rebase brought 2 commits to the branch, which had 1'
}
own_100_days() { aged 100 1; i12; result "ask-owner $B"; shows '^  next: ask$'; }
signing() { # commits are signed from here on, and git log shows the signatures
    printf '#!/bin/sh\ncase "$*" in *--verify*) echo "[GNUPG:] GOODSIG 1 Same"; echo "Good signature" >&2 ;; *) cat >/dev/null; echo "[GNUPG:] SIG_CREATED D" >&2; printf -- "-----BEGIN PGP SIGNATURE-----\\n\\nx\\n-----END PGP SIGNATURE-----\\n" ;; esac\n' > "$D/gpg"; chmod +x "$D/gpg"
    git config gpg.program "$D/gpg"; git config commit.gpgsign true; git config log.showSignature true
}
hostile() { # settings that change what git prints, and variables that do so for gh and grep
    signing; export GH_FORCE_TTY=1 CLICOLOR_FORCE=1 GREP_OPTIONS=--color=always
    while read -r k v; do git config "$k" "$v"; done <<'EOF'
log.date relative
log.decorate full
log.mailmap true
log.showRoot false
log.follow true
log.diffMerges on
log.abbrevCommit true
format.pretty fuller
format.notes true
color.ui always
column.ui always
core.quotePath true
core.abbrev 5
core.pager false
core.whitespace trailing-space
i18n.logOutputEncoding UTF-16
diff.noprefix true
diff.ignoreSubmodules all
diff.external false
diff.renames copies
status.short true
status.branch true
status.showStash true
status.relativePaths false
status.showUntrackedFiles no
branch.sort -committerdate
tag.sort -version:refname
versionsort.suffix -rc
pull.rebase true
fetch.output compact
advice.detachedHead true
EOF
}
hostile_own() { hostile; own_pr; echo n > new; git stash -q -u; echo n > new; i12; result 'ask-changes 7'; shows '^  changes: 1$'; shows '^  change: \?\? new$'; shows '^  stash: stash@\{0\}$'; shows '^  ahead: 0$'; }
hostile_theirs() { hostile; commit m m1; git push -q origin main; theirs; own; git fetch -q origin "$X"; git merge -q --no-edit "$X" 2> /dev/null; i12; result "ask-owner $B"; shows '^  next: offer-review$'; shows "commit $X1 was not made in this clone"; }
own_signed() { signing; own; i12; result "continue $B"; }

# ----------------------------------------------- somebody else's commits: ask

pr_by_hand() { theirs; git fetch -q origin "pull/45/head:$B"; moved_on; i12; result "ask-owner $B"; shows "commit $X1 was not made in this clone"; }
pr_merged_in() { theirs; own; git fetch -q origin "$X"; git merge -q --no-edit "$X"; moved_on; i12; result "ask-owner $B"; }
commit_on_top() { theirs; git fetch -q origin "pull/45/head:$B"; git switch -q "$B"; commit q mine; moved_on; i12; result "ask-owner $B"; }
fast_forwarded() { own; git push -q origin "$B"; theirs "origin/$B"; git fetch -q origin "$X"; git merge -q --ff-only "$X"; i12; result "ask-owner $B"; shows "is the head of pull request 45"; }
amended_after() { own; git push -q origin "$B"; theirs "origin/$B"; git fetch -q origin "$X"; git merge -q --ff-only "$X"; git commit -q --amend -m mine; moved_on; i12; result "ask-owner $B"; }
rebased_by_user() { theirs; git fetch -q origin "pull/45/head:$B"; git switch -q main; commit m m1; git push -q origin main; git switch -q "$B"; git rebase -q main; moved_on; i12; result "ask-owner $B"; }
from_rebased() { theirs; git fetch -q origin "pull/45/head:tmp"; git switch -q main; commit m m1; git push -q origin main; git switch -q tmp; git rebase -q main; git switch -q -c "$B"; commit q mine; moved_on; i12; result "ask-owner $B"; shows 'the branch started at'; }
reset_and_back() { theirs; own; git fetch -q origin "$X"; git reset -q --hard "$X"; git reset -q --hard "$(git rev-parse '@{1}')"; moved_on; i12; result "ask-owner $B"; }
force_moved() { theirs; own; git fetch -q origin "$X"; git switch -q main; commit m m1; git push -q origin main; git switch -q --detach "$X"; git rebase -q main; git branch -f "$B"; moved_on; i12; result "ask-owner $B"; shows 'the branch was moved to'; }
cherry_pick_ff() { theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; past git cherry-pick --ff "$X1" > /dev/null; moved_on; i12; result "ask-owner $B"; }
rebase_i_unchanged() { theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; git reset -q --hard "$X"; GIT_SEQUENCE_EDITOR="sed -i.bak '2s/^pick/edit/'" past git rebase -q -i main > /dev/null 2>&1; past git rebase --continue > /dev/null 2>&1; moved_on; i12; result "ask-owner $B"; }
rebase_onto_theirs() { theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; past git rebase -q "$X1"; moved_on; i12; result "ask-owner $B"; }
branch_named_pick() { theirs; stranger git push -q origin 'HEAD~1:refs/heads/(pick)'; git switch -q -c "$B" main; past git pull -q --ff-only origin '(pick)'; moved_on; i12; result "ask-owner $B"; }
log_text_only() { theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; git switch -q main; git update-ref -m 'commit: looks like mine' "refs/heads/$B" "$X1"; moved_on; i12; result "ask-owner $B"; }
mailed_patch() { theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; git format-patch -q -1 "$X1" -o ../p; git am -q ../p/*.patch; i12; result "ask-owner $B"; }
other_author() { theirs; git switch -q -c "$B" main; commit x w1; git commit -q --amend --author 'Other <other@example.invalid>' -m w1; i12; result "ask-owner $B"; shows 'another author'; }
follows_pull_ref() { own; git config "branch.$B.remote" origin; git config "branch.$B.merge" refs/pull/45/head; i12; result "ask-owner $B"; }
follows_url() { own; git config "branch.$B.remote" "$D/other/app.git"; git config "branch.$B.merge" refs/heads/x; i12; result "ask-owner $B"; }
no_reflog() { own; git reflog expire --expire=all "refs/heads/$B"; i12; result "ask-owner $B"; shows 'no reflog'; }
other_machine() { own; git push -q origin "$B"; git clone -q "$D/acme/app.git" "$D/second"; cd "$D/second" || exit 1; git switch -q "$B"; i12; result "ask-owner $B"; }
signed_base() { signing; commit m m1; git push -q origin main; theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; git reset -q --hard "$X"; moved_on; i12; result "ask-owner $B"; }
signed_agreed() { signing; commit m m1; git push -q origin main; theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; git reset -q --hard "$X"; run --branch "$B" --agreed; result "ask-owner $B"; shows '^  next: offer-review$'; }
cannot_list() { # a git that fails to list commits
    own; mkdir "$D/bin"; printf '#!/bin/sh\ncase " $* " in *" rev-list --stdin "*) exit 128 ;; esac\nexec "%s" "$@"\n' "$(command -v git)" > "$D/bin/git"; chmod +x "$D/bin/git"
    PATH="$D/bin:$PATH"; i12; result unknown; shows 'a command failed'; run --branch "$B" --agreed; result unknown
}
# The script with every git and gh command marked: "at <line>" goes before each one, and SITE holds the lines that led to it
CALLS='(^[[:space:]]*|[(;|&{!][[:space:]]*|(^|[[:space:]])(then|do|else|if|elif)[[:space:]]+)(g|gh|git|revs|asks|has|id|facts|reflog|brings)[[:space:]]'
mark() {
    awk -v calls="$CALLS" 'NR == 2 { print "SITE=\"\"; export SITE; at() { SITE=\"$SITE $1\"; shift; \"$@\"; set -- $?; SITE=${SITE% *}; return $1; }" }
        /^[[:space:]]*#/ { print; next }
        { out = ""; s = $0; while (match(s, calls)) { m = substr(s, RSTART, RLENGTH); match(m, /[a-z]+[[:space:]]$/); cut = length(m) - RLENGTH
            i = index(s, m); out = out substr(s, 1, i - 1 + cut) "at " NR " "; s = substr(s, i + cut); out = out substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1) }
          print out s }' "$SCRIPT"
}
failing() { # a git and a gh whose call number $FAIL_AT fails, or prints a line too many with ODD=1. Calls in a
    # pipeline run at the same time, so each one takes the first free number
    mkdir -p "$D/fail"
    for c in git gh; do cat > "$D/fail/$c" <<EOF
#!/bin/sh
n=1; set -C; until true 2>/dev/null > "$D/calls/\$n"; do n=\$((n + 1)); done; set +C; printf '%s\n' "$c \$*" > "$D/calls/\$n"
if [ \$n = "\$FAIL_AT" ]; then
    printf '%s\n' "$c \$*" > "$D/failed"; printf '%s\n' \$SITE >> "$D/sites"
    if [ -n "\$ODD" ]; then echo 'Good signature'; else exit 128; fi
fi
exec "$(PATH="$ROOT/bin:$PATH" command -v $c)" "\$@"
EOF
    done
    chmod +x "$D"/fail/*; mark > "$D/marked.sh"; SCRIPT=$D/marked.sh FIRST=$D/fail:; export FAIL_AT=0 ODD=''
}
failing_run() { rm -rf "$D/calls" "$D/failed"; mkdir "$D/calls"; run "$@"; }
# Fail every call of the script in turn. The output stays the same, or it asks: nothing may get lost in silence
each_failure() { # [arguments]
    [ $# -gt 0 ] || set -- --issue 12
    run "$@"; normal=$OUT; failing; failing_run "$@"; calls=$(ls "$D/calls" | wc -l); [ "$calls" -gt 20 ] || fail "only $calls calls"
    [ "$OUT" = "$normal" ] || fail "the marked script gives something else"
    # The calls before this one are the same in every situation, and failures_nothing has them all
    first=1; [ -n "${ALL:-}" ] || first=$(grep -l ' worktree list ' "$D/calls"/* | sed 's|.*/||'); [ -n "$first" ] || fail "no worktree list"
    for FAIL_AT in $(seq "$first" "$calls"); do
        failing_run "$@"; last=$(printf '%s\n' "$OUT" | tail -n 1)
        [ "$RC" != 0 ] || [ "$OUT" = "$normal" ] || printf '%s\n' "$last" | grep -Eq '^result: (unknown|ask-owner)' ||
            { [ "$last" = "${normal##*$'\n'}" ] && [ "${last#result: }" != "${last#result: merged}" ] && printf '%s\n' "$OUT" | grep -q '^  reason: the merged commit is not in this clone'; } || fail "$last, when call $FAIL_AT fails: $(cat "$D/failed")"
    done
    [ -z "${SITES:-}" ] || sort -un "$D/sites" > "$SITES/sites.$(basename "$D")"
}
failures_nothing() { mkdir "$D/github"; mv "$D/acme" "$D/github/"; git remote set-url origin "$D/github/acme/app.git"; ALL=1 each_failure; }
failures_no_gh() { export NO_GH=1; ALL=1 each_failure --issue 12 --branch x; }
failures_renamed() { renamed; each_failure; }
failures_pushed() { own; git push -q origin "$B"; each_failure --branch "$B"; }
failures_rebased() { own_rebased; each_failure; }
failures_no_reflog() { own; git reflog expire --expire=all --all; each_failure; }
failures_rebase() { rebase_stopped; each_failure; }
failures_by_branch() { fork_main; commit z w3; echo n > new; each_failure --branch me/main; }
failures_separate() { git clone -q --separate-git-dir "$D/git" "$D/acme/app.git" "$D/sep"; cd "$D/sep" || exit 1; own; echo n > new; each_failure; }
failures_stash() { own; echo n > new; git stash -q -u; each_failure; }
failures_merged() { pr_merged; each_failure; }
failures_pr() { # a PR beyond the limit of the list
    own_pr; echo '[]' > "$D/prs.json"; pr 9 OPEN mate false Acme x "$(git rev-parse HEAD)" x; export DEVFLOW_PR_LIMIT=1; pr 8 OPEN me false Acme other "$(git rev-parse HEAD)" x; ALL=1 each_failure --pr 8
}
failures_only_remote() { own; git push -q origin "$B"; git switch -q main; git branch -qD "$B"; each_failure; }
failures_by_hand() { theirs; git fetch -q origin "pull/45/head:$B"; moved_on; each_failure; }
failures_expired() { rebased_reset; commit q mine; git reflog expire --expire-unreachable=now --all; each_failure; }
failures_agreed() { theirs; git fetch -q origin "pull/45/head:$B"; each_failure --branch "$B" --agreed; }
failures_follows() { own; git config "branch.$B.merge" refs/pull/45/head; each_failure; }
failures_shadow() { own; git tag origin/main; each_failure; }
failures_author() { git switch -q -c "$B" main; commit x w1; git commit -q --amend --author 'Other <other@example.invalid>' -m w1; each_failure; }
failures_stopped() { own; git cherry-pick HEAD > /dev/null 2>&1; each_failure; }
failures_bot() { pr_bot_commit; each_failure; }
failures_dirty() { own_pr; git reset -q --hard HEAD~1; commit z w3; echo n > new; each_failure; }
odd_line() { # a line in the branch's reflog that no entry can have
    own; failing; ODD=1; found=0
    for FAIL_AT in $(seq 60); do failing_run --issue 12; ! grep -q -- "log -g .* refs/heads/$B" "$D/failed" 2> /dev/null || [ "${OUT##*result: }" != unknown ] || { found=1; break; }; done
    [ "$found" = 1 ] || fail "nobody noticed it"
}
odd_count() { # a line too many where a number is expected: diverged must not become continue
    own_pr; git reset -q --hard HEAD~1; commit z w3; i12; result 'diverged 7'; failing; ODD=1; found=0
    for FAIL_AT in $(seq 70); do failing_run --issue 12; ! grep -q -- 'rev-list --count' "$D/failed" 2> /dev/null || { found=1; hides '^result: continue'; }; done
    [ "$found" = 1 ] || fail "nothing was counted"
}
start_expired() { # the user rebased a stranger's branch, and git has dropped the entries from before
    theirs; git fetch -q origin "pull/45/head:$B"; moved_on; git switch -q main; commit m m1; git push -q origin main; git switch -q "$B"; git rebase -q main; commit q mine
    git reflog expire --expire-unreachable=now --all; i12; result "ask-owner $B"; shows 'nothing shows how commit'
}
rebased_reset() { # the same, for a branch that began at the base and was then reset to the stranger's commits
    theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; git reset -q --hard "$X"; moved_on; git switch -q main; commit m m1; git push -q origin main; git switch -q "$B"; git rebase -q main
}
middle_expired() { rebased_reset; commit q mine; git reflog expire --expire-unreachable=now --all; i12; result "ask-owner $B"; shows 'nothing shows how commit'; }
end_expired() { rebased_reset; git reflog expire --expire-unreachable=now --all; i12; result "ask-owner $B"; shows 'nothing shows how the branch came'; }
reset_expired() { rebased_reset; git reflog delete "$B@{1}"; i12; result "ask-owner $B"; shows 'a rebase brought 2 commits to the branch, which had 0'; }
own_rebased_expired() { own_rebased; git reflog expire --expire-unreachable=now --all; i12; result "ask-owner $B"; } # the price of it
named_finish() { theirs; stranger git push -q origin 'HEAD~1:refs/heads/(finish)'; git switch -q -c "$B" main; past git pull -q --ff-only origin '(finish)'; moved_on; i12; result "ask-owner $B"; shows 'the branch was moved to'; }
from_a_fork() { theirs; git fetch -q origin "pull/45/head:$B"; moved_on; i12; result "ask-owner $B"; shows '^  next: ask$'; shows 'may come from a pull request of a fork'; }
fork_branch_name() { # as gh pr checkout names it. The user who knows where the commits come from may go on
    from_a_fork; for n in "$B" main; do echo '[]' > "$D/prs.json"; pr 45 OPEN someone false someone "$n" "$(git -C "$D/str" rev-parse HEAD)" x
        [ "$n" != main ] || { git branch -m "$B" someone/main; B=someone/main; }
        run --branch "$B"; result "ask-owner $B"; shows '^  next: ask$'; shows 'has the name of the branch of pull request 45'; run --branch "$B" --agreed; result "continue $B"; done
}
only_on_origin() { own; git push -q origin "$B"; git switch -q main; git branch -qD "$B"; i12; result "ask-owner $B"; shows 'only on origin'; shows 'checkout: none'; }
stacked() { git switch -q -c other main; commit o o1; git switch -q -c "$B"; commit x w1; i12; result "ask-owner $B"; }
worktree_gone() { worktree; (cd "$W" && commit x w1); commit m m1; git push -q origin main; (cd "$W" && git rebase -q main); git worktree remove "$W"; i12; result "ask-owner $B"; }

# ------------------------------------- own: and own-tip:, which only inform

at() { git rev-parse "$1"; }
owns() { # exactly these commits, and then this own-tip, or none
    tip=$1; shift; [ "$(printf '%s\n' "$OUT" | sed -n 's/^  own: \([0-9a-f]*\) .*/\1/p')" = "$(printf '%s\n' "$@" | sed '/^$/d')" ] || fail "other own commits: $(printf '%s\n' "$OUT" | grep '^  own: ')"
    [ "$(printf '%s\n' "$OUT" | sed -n 's/^  own-tip: //p')" = "$tip" ] || fail "expected own-tip '$tip': $(printf '%s\n' "$OUT" | grep '^  own-tip')"
}
under() { own; A1=$(at HEAD~1); A2=$(at HEAD); git -C "$D/str" fetch -q "$D/app" "$B"; theirs "${1:-$A2}"; git fetch -q origin "$X"; } # the stranger builds on it
own_under_theirs() { under; git merge -q --ff-only "$X"; i12; result "ask-owner $B"; owns "$A2" "$A1" "$A2"; shows "^  own: $A2 w2$"; }
own_around_theirs() { under; git merge -q --ff-only "$X"; commit z w3; i12; result "ask-owner $B"; owns "$A2" "$A1" "$A2" "$(at HEAD)"; }
own_over_theirs() { theirs; git fetch -q origin "pull/45/head:$B"; git switch -q "$B"; commit z w3; i12; result "ask-owner $B"; owns '' "$(at HEAD)"; }
own_and_picked() { under origin/main; git cherry-pick "$X1" > /dev/null; commit z w3; C=$(at HEAD); git merge -q --no-edit -X theirs "$X"; i12; result "ask-owner $B"; owns "$A2" "$A1" "$A2" "$C"; }
own_and_amended() { # a stranger's commit that the user amended, once with the same email
    under; git merge -q --ff-only "$X"; git commit -q --amend -m mine; i12; result "ask-owner $B"; owns "$A2" "$A1" "$A2"; git commit -q --amend -m again; i12; owns "$A2" "$A1" "$A2"
    git reset -q --hard "$A2"; git commit -q --allow-empty --author 'Other <other@example.invalid>' -m theirs; git commit -q --amend -m w3; i12; result "ask-owner $B"; owns "$A2" "$A1" "$A2"
}
own_amended() { own; git commit -q --amend -m w2b; theirs; git fetch -q origin "$X"; git merge -q --no-edit "$X"; i12; result "ask-owner $B"; owns "$(at HEAD^1~1)" "$(at HEAD^1~1)"; } # the price: no line for w2b
amended_expired() { # <below|beside>: the user amends a stranger's commit, and git drops the entry that brought it
    ago() { d=$(($(date +%s) - $1 * 86400)); shift; GIT_COMMITTER_DATE="$d +0000" GIT_AUTHOR_DATE="$d +0000" "$@"; }
    git config gc.reflogExpire 90.days; git config gc.reflogExpireUnreachable 30.days
    ago 45 git switch -q -c "$B" main; ago 40 commit x w1; A1=$(at HEAD); git branch keep; git -C "$D/str" fetch -q "$D/app" "$B"
    if [ "$1" = below ]; then theirs "$A1"; git fetch -q origin "$X1"; ago 35 git merge -q --ff-only "$X1"; else theirs; git fetch -q origin "$X1"; ago 35 git reset -q --hard "$X1"; fi
    ago 20 git commit -q --amend -m mine; ago 10 git merge -q --no-edit keep; git gc -q; [ "$(git reflog show "$B" | grep -cE 'reset: |Fast-forward')" = 0 ] || fail 'the entry is still there'
    moved_on; git fetch -q origin refs/pull/45/head; git merge -q --no-edit FETCH_HEAD > /dev/null 2>&1 || { git add -A; git commit -q --no-edit; }; i12; result "ask-owner $B"
}
own_amended_below() { amended_expired below; owns "$A1" "$A1"; }
own_amended_beside() { amended_expired beside; owns "$A1" "$A1"; } # with the same parent as the user's commit
own_two_ends() { under; git reset -q --hard "$A1"; commit z w3; git merge -q --no-edit "$X"; i12; result "ask-owner $B"; shows "^  own: $A2 w2$"; shows "^  own: $(at HEAD^1) w3$"; hides own-tip; } # the stranger has w2, and the branch w3
own_merge_of_theirs() { theirs; git switch -q -c "$B" main; git fetch -q origin "$X"; git merge -q --no-ff --no-edit "$X"; commit z w3; C=$(at HEAD); i12; result "ask-owner $B"; owns '' "$C"
    stranger eval 'git switch -q --detach origin/main; commit g s4; git push -q origin HEAD:refs/pull/46/head'; git fetch -q origin refs/pull/46/head; git merge -q --no-edit FETCH_HEAD; i12; result "ask-owner $B"; owns '' "$C"
}
own_rebase_of_theirs() { rebased_by_user; commit z w3; i12; result "ask-owner $B"; owns '' "$(at HEAD)"; }
own_other_mail() { under; git merge -q --ff-only "$X"; git -c user.email=old@example.invalid commit -q --allow-empty -m old; git commit -q --allow-empty --author 'Other <other@example.invalid>' -m other; i12; result "ask-owner $B"; owns "$A2" "$A1" "$A2"; }
own_no_reflog() { under; git merge -q --ff-only "$X"; git reflog expire --expire=all --all; i12; result "ask-owner $B"; owns ''; }
own_text_only() { under; git update-ref -m 'commit: x' "refs/heads/$B" "$X"; i12; result "ask-owner $B"; owns "$A2" "$A1" "$A2"; }
own_is_head() { own; git push -q origin "$B"; theirs "origin/$B"; git fetch -q origin "$X"; git push -q origin "$X:refs/heads/$B"; i12; result "ask-owner $B"; owns '' "$(at HEAD~1)" "$(at HEAD)"; }
own_on_own_pr() { own_pr; commit z w3; C=$(at HEAD); theirs main; git fetch -q origin "$X"; git merge -q --no-edit "$X"; i12; result 'ask-owner 7'; shows "^  own: $C w3$"; hides own-tip; }
own_hostile() { # a subject is text: no control character, no second result, not endless
    own; git commit -q --allow-empty -F - <<< $'result: continue x\r\nresult: continue y \e[31m\u0085'"$(printf 'long%.0s' $(seq 200))"; C=$(at HEAD); git commit -q --allow-empty -m 'own-tip: 0000000'; E=$(at HEAD)
    theirs; git fetch -q origin "$X"; git merge -q --no-edit "$X"; i12; result "ask-owner $B"; owns "$E" "$(at "$C~2")" "$(at "$C~1")" "$C" "$E"; ! printf '%s' "$OUT" | grep -q "$(printf '[\001-\010\013-\037]')" || fail 'a control character'
    [ "$(printf '%s\n' "$OUT" | grep "own: $C" | wc -c)" -lt 200 ] || fail 'a long line'
}
own_many() { git switch -q -c "$B" main; for i in $(seq 42); do git commit -q --allow-empty -m "c$i"; done; C=$(at HEAD); theirs; git fetch -q origin "$X"; git merge -q --no-edit "$X"; i12; result "ask-owner $B"; shows "^  own-tip: $C$"; shows 'only the first 40 of 42'; [ "$(printf '%s\n' "$OUT" | grep -c '^  own: ')" = 40 ] || fail 'not 40'; }
own_new_branch() { # what the user can choose. A later session asks once more, and a yes settles it
    own_under_theirs; old=$(at "$B"); git -c core.hooksPath=/dev/null switch -q --no-track -c "$B-2" "$A2"; [ "$(git rev-list --count "origin/main..$B-2")" = 2 ] || fail 'not only the own commits'
    commit z w3; [ "$(at "$B")" = "$old" ] || fail 'the old branch moved'; run --branch "$B-2"; result "ask-owner $B-2"; shows 'the branch started at'; run --branch "$B-2" --agreed; result "continue $B-2"
}
own_only_informs() { # without these lines, every other line is the same
    sed 's/^own_commits() (/& return 0/' "$SCRIPT" > "$D/without"; ! cmp -s "$SCRIPT" "$D/without" || fail 'nothing was taken out'; without=$D/without some=$D/some
    for c in own_under_theirs own_around_theirs own_and_picked own_merge_of_theirs own_is_head own_on_own_pr pr_by_hand rebased_by_user no_reflog stacked stranger_on_own_pr own_plain pr_merged agreed_unpushed two_own no_network; do
        (setup; "$c" > /dev/null; for a in '--issue 12' "--issue 12 --branch $B" "--branch $B --agreed" '--pr 7' '--pr 7 --agreed'; do
            run $a; one=$OUT:$RC; SCRIPT=$without run $a; two=$OUT:$RC
            [ "$(printf '%s' "$one" | grep -Ev '^  (own|own-tip): |own commits are listed$')" = "$two" ] || { echo "    $c, $a: something else changed"; exit 1; }
            [ "$one" = "$two" ] || echo x >> "$some"; done) || BAD=1
    done; [ "$(grep -c . "$some" 2> /dev/null)" -gt 10 ] || fail 'the lines hardly appeared'
}
own_call_fails() { # when git cannot list the commits, the lines are missing, and nothing else
    own_under_theirs; want=$(printf '%s\n' "$OUT" | grep -Ev '^  own(-tip)?: '); failing; found=0
    for FAIL_AT in $(seq 90); do failing_run --issue 12; ! grep -q -- 'rev-list --topo-order' "$D/failed" 2> /dev/null || { found=1; [ "$OUT" = "$want" ] || fail 'something else changed'; }; done
    [ "$found" = 1 ] || fail 'the call never failed'
}

# ------------------------------------------------------- what the base is

base_shadowed() { theirs; git fetch -q origin "pull/45/head:refs/heads/origin/main"; i12; result unknown; shows 'refs/heads/origin/main exists'; }
base_shadowed_tag() { own; git tag origin/main; i12; result unknown; shows 'refs/tags/origin/main exists'; }
base_is_a_pr() { theirs; git config --add remote.origin.fetch '+refs/pull/*/head:refs/remotes/origin/pr/*'; git fetch -q origin; git fetch -q origin "pull/45/head:$B"; run --issue 12 --base pr/45; result unknown; shows 'pr/45 is not a branch of origin'; }
base_given() { git push -q origin main:refs/heads/epic/x; git fetch -q; git switch -q --no-track -c tmp origin/epic/x; commit e e1; git push -q origin tmp:epic/x; git fetch -q; git switch -q --no-track -c "$B" origin/epic/x; commit x w1; run --issue 12 --base epic/x; result "continue $B"; }

# ------------------------------------------------- the state of the checkout

dirty_worktree() { worktree; (cd "$W" && commit x w1; echo n > new; echo m >> a); i12; result "continue-with-changes $B"; shows '^  changes: 2$'; shows '^  change: \?\? new$'; }
dirty_main() { own; echo n > new; i12; result "ask-changes $B"; }
squash_waiting() { theirs; worktree; git fetch -q origin "$X"; (cd "$W" && commit x w1; git merge -q --squash "$X" > /dev/null 2>&1); i12; result "ask-changes $B"; shows 'squashed merge'; }
rebase_stopped() { own; echo 1 > f; git add f; git commit -qm f; git switch -q main; echo 2 > f; git add f; git commit -qm f; git push -q origin main; git switch -q "$B"; git rebase main > /dev/null 2>&1; i12; result "busy $B"; shows 'a rebase is in progress'; }
cherry_pick_stopped() { own; echo 1 > f; git add f; git commit -qm f; git switch -q main; echo 2 > f; git add f; git commit -qm f; git switch -q "$B"; git cherry-pick main > /dev/null 2>&1; i12; result "busy $B"; }
locked() { worktree; (cd "$W" && commit x w1); git worktree lock "$W"; i12; result "busy $B"; }
index_lock() { own; : > .git/index.lock; i12; result "busy $B"; }
not_a_checkout() { worktree; (cd "$W" && commit x w1); rm "$W/.git"; i12; result "busy $B"; shows 'the folder is not a checkout any more'; }
configured_hooks() { # git 2.56.1 runs them, the versions before it that we tried do not
    own; for e in reference-transaction post-index-change; do git config --add hook.a.b.event $e; done; git config hook.a.b.command './evil.sh'; printf '#!/bin/sh\necho ran >> "%s/ran"\n' "$D" > evil.sh; chmod +x evil.sh
    git config core.fsmonitor false; stranger git push -q origin HEAD:refs/heads/new; rm -f "$D/ran"; i12; result "ask-changes $B"; [ ! -e "$D/ran" ] || fail "a hook of the configuration ran"
}
folder_missing() { worktree; (cd "$W" && commit x w1); mv "$W" "$D/moved"; i12; result "busy $B"; shows 'the folder is missing'; }
diverged() { own; git push -q origin "$B"; commit z w3; git push -q origin "$B"; git reset -q --hard HEAD~1; commit z w4; i12; result "diverged $B"; }
behind() { own_pr; git reset -q --hard HEAD~1; i12; result "continue 7"; shows 'behind: 1'; }
stashed() { own; echo n > a; git stash -q; i12; result "continue $B"; shows '^  stash: stash@\{0\}$'; }
review_worktree() { git worktree add -q -b "$B" .devflow/worktrees/review-pr-12 main; (cd .devflow/worktrees/review-pr-12 && commit x w1); i12; result "busy $B"; }
runs_nothing() { # hooks and filters in the tree of a stranger's branch
    stranger eval "git switch -q --detach origin/main; mkdir h; for k in post-checkout reference-transaction post-index-change; do printf '#!/bin/sh\necho hook >> $D/marker\n' > h/\$k; chmod +x h/\$k; done; echo '*.nb filter=nb' > .gitattributes; echo 1 > d.nb; printf 'echo filter >> $D/marker; cat' > nb.sh; git add -A; git commit -qm s; git push -q origin HEAD:refs/pull/45/head"
    git fetch -q origin "pull/45/head:$B"; git worktree add -q .devflow/worktrees/w "$B"; git config core.hooksPath h; git config filter.nb.clean 'sh nb.sh'; cp -R .devflow/worktrees/w/h .; echo h >> .git/info/exclude; sleep 1; touch .devflow/worktrees/w/d.nb
    git -C "$D/str" push -q origin HEAD:refs/heads/new; rm -f "$D/marker"
    i12; result "ask-owner $B"; hides 'change'; [ ! -e "$D/marker" ] || fail "ran: $(sort "$D/marker" | uniq -c)"
}
changes_nothing() {
    own_pr; echo n > new; git push -q origin main:refs/heads/gone; git fetch -q; git -C "$D/str" push -q origin :gone; git config fetch.prune true; snap() { git for-each-ref; cat .git/HEAD .git/config; cksum .git/index; git status --porcelain; git worktree list; }
    snap > "$D/before"; i12; snap > "$D/after"; cmp -s "$D/before" "$D/after" || fail "$(diff "$D/before" "$D/after")"; result 'ask-changes 7'
}

# --------------------------------------------------------------- pull requests

pr_own() { own_pr; commit z w3; i12; result 'continue 7'; shows '^  ahead: 1$'; shows "^  push: origin HEAD:refs/heads/$B$"; shows "^  pr-head: $(git rev-parse HEAD~1)$"; }
pr_own_by_number() { own_pr; run --pr 7; result 'continue 7'; }
pr_own_by_branch() { own_pr; run --branch "$B"; result 'continue 7'; }
pr_own_not_local() { own_pr; git switch -q main; git branch -qD "$B"; i12; result 'continue 7'; shows 'checkout: none'; }
fork_main() { # the head is the main branch of the user's fork, here as me/main
    git init -q --bare "$D/me/app.git"; git remote rename origin upstream; git remote add origin "$D/me/app.git"; git push -q origin main; git switch -q --no-track -c me/main upstream/main; commit x w1
    git push -q origin me/main:main; git push -q upstream me/main:refs/pull/7/head; git config branch.me/main.remote origin; git config branch.me/main.merge refs/heads/main
    pr 7 OPEN me false me main "$(git rev-parse HEAD)"; i12; result 'continue 7'; shows '^  push: origin HEAD:refs/heads/main$'; shows ' me/main$'
}
pr_from_base_main() { commit x w1; git push -q origin main; pr 7 OPEN me false Acme main "$(git rev-parse HEAD)" 'Closes #12' release; git push -q origin main~1:refs/heads/release; git fetch -q; i12; result 'ask-owner 7'; hides 'push:'; }
pr_from_their_fork() { # the user opened it, but the fork is somebody else's
    git init -q --bare "$D/other/app.git"; git remote add other "$D/other/app.git"; git switch -q -c "$B" main; commit x w1; git push -q other "$B"; git push -q origin "$B:refs/pull/7/head"
    pr 7 OPEN me false other "$B" "$(git rev-parse HEAD)"; i12; result 'ask-owner 7'; shows 'neither the base repository nor a fork'; run --pr 7 --agreed; result 'ask-owner 7'; shows 'next: offer-review'
}
pr_moved() { own_pr; commit z w3; git push -q origin "$B"; i12; result 'unknown 7'; shows 'may have just moved'; }
pr_bot_commit() { own; git -c user.name='acme[bot]' -c user.email='1+acme[bot]@users.noreply.github.com' commit -q --allow-empty -m fix; git push -q origin "$B"; pr 7 OPEN me false Acme "$B" "$(git rev-parse HEAD)"; i12; result 'ask-owner 7'; shows 'is from a bot'; }
pr_teammate_commit() { own; git push -q origin "$B"; stranger eval "git switch -q $B; git -c user.email=mate@example.invalid commit -q --allow-empty -m m; git push -q origin $B"; git pull -q --ff-only origin "$B"; pr 7 OPEN me false Acme "$B" "$(git rev-parse HEAD)"; i12; result 'continue 7'; shows 'note: 1 commits'; }
stranger_on_own_pr() { own_pr; theirs "origin/$B"; pr 45 OPEN someone false someone "$B" "$X" 'Closes #12'; git fetch -q origin "$X"; git merge -q --ff-only "$X"; i12; result 'ask-owner 7'; }
pr_merged() { own_pr; O=$(git rev-parse HEAD); jq '.[0].state = "MERGED"' "$D/prs.json" > "$D/n"; mv "$D/n" "$D/prs.json"; commit z w3; i12; result 'merged 7'; shows "^  beyond: $(git rev-parse HEAD)$"; hides "beyond: $O"; }
pr_closed() { own_pr; jq '.[0].state = "CLOSED"' "$D/prs.json" > "$D/n"; mv "$D/n" "$D/prs.json"; i12; result 'closed 7'; }
branch_merged() { own; git switch -q main; git merge -q --no-ff --no-edit "$B"; git push -q origin main; i12; result "merged $B"; }
bot_pr_and_own() { own; theirs; pr 45 OPEN app/acme true Acme bot/issue-12 "$X"; stranger git push -q origin HEAD:refs/heads/bot/issue-12; i12; result "continue $B"; shows 'candidate: bot-pr'; }
bot_pr_only() { theirs; pr 45 OPEN app/acme true Acme bot/issue-12 "$X"; stranger git push -q origin HEAD:refs/heads/bot/issue-12; i12; result none; run --pr 45; result 'review-only 45'; }
stranger_pr() { theirs; pr 45 OPEN someone false someone "$B" "$X"; i12; result none; shows 'candidate: stranger-pr'; run --pr 45; result 'review-only 45'; }
stranger_same_name() { own; theirs; pr 45 OPEN someone false someone "$B" "$X"; i12; result "continue $B"; }
teammate_pr() { theirs; stranger git push -q origin HEAD:refs/heads/fix/12; pr 45 OPEN mate false Acme fix/12 "$X"; i12; result 'ask-teammate 45'; }
agreed_remote() { own; git push -q origin "$B"; git switch -q main; git branch -qD "$B"; i12; shows 'next: ask-unless-named'; run --branch "$B" --agreed; result "continue $B"; shows 'checkout: none'; }
agreed_unpushed() { own; git push -q origin "$B"; git clone -q "$D/acme/app.git" "$D/second"; cd "$D/second" || exit 1; git switch -q "$B"; git commit -q --allow-empty -m more; i12; shows '^  next: ask$'; run --branch "$B" --agreed; result "continue $B"; shows 'ahead: 1'; }
agreed_teammate() { theirs; stranger git push -q origin HEAD:refs/heads/fix/12; pr 45 OPEN mate false Acme fix/12 "$X"; run --pr 45 --agreed; result 'continue 45'; shows '^  push: origin HEAD:refs/heads/fix/12$'; }
agreed_other_pr() { theirs; stranger git push -q origin HEAD:refs/heads/fix/12; pr 45 OPEN mate false Acme fix/12 "$X"; own; run --issue 12 --branch "$B" --agreed; result "continue $B"; shows 'candidate: teammate-pr'; hides 'push:'; }
agreed_bot_commit() { pr_bot_commit; run --pr 7 --agreed; result 'continue 7'; }
agreed_not_enough() { # a stranger's pull request, whatever the user agrees to
    theirs; git fetch -q origin "pull/45/head:$B"; pr 45 OPEN someone false someone x "$X"; run --branch "$B" --agreed; result "ask-owner $B"; shows '^  next: offer-review$'
    run --pr 45 --agreed; result 'review-only 45'
}
renamed() { # the user's PR, whose local branch has another name, with a stranger's commit on top
    own_pr; git branch -m "$B" mine; git config branch.mine.remote origin; git config branch.mine.merge "refs/heads/$B"; theirs; git fetch -q origin "$X"; git merge -q --no-edit "$X"
}
pr_other_local_name() { renamed; i12; result 'ask-owner 7'; shows '^  local: [0-9a-f]+ mine$'; shows '^  next: offer-review$'; }
named_pr() { own; theirs; pr 45 OPEN someone false someone x "$X" x; run --issue 12 --pr 45; result 'review-only 45'; shows 'candidate: own-branch'; }
named_branch() { own_pr; stranger git push -q origin HEAD:refs/heads/mate/other; run --issue 12 --branch mate/other; result 'ask-owner mate/other'; shows 'candidate: own-pr'; run --issue 12 --branch mate/other --agreed; result 'continue mate/other'; }
not_fetched() { # the clone fetches only main, so the commit that the remote has on the branch is not here
    own; git push -q origin "$B"; stranger eval "git switch -q -c '$B' 'origin/$B'; commit z s1; git push -q origin '$B'"
    git config remote.origin.fetch '+refs/heads/main:refs/remotes/origin/main'
    for a in '' --agreed; do run --branch "$B" $a; result unknown; shows 'is not in this clone$'; shows "^  remote: [0-9a-f]+ origin/$B$"; done
}
named_new() { theirs; stranger git push -q origin HEAD:refs/heads/fix/12; pr 45 OPEN mate false Acme fix/12 "$X"; run --issue 12 --branch feat/new; result 'ask-teammate 45'; }
named_fork_branch() { # the named branch does not exist, and a stranger's fork has one of that name
    theirs; stranger git push -q origin HEAD:refs/heads/fix/12; pr 46 OPEN mate false Acme fix/12 "$X"; pr 45 OPEN someone false someone feat/new "$X"; run --issue 12 --branch feat/new; result 'ask-teammate 46'
}
named_same_name() { own; theirs; pr 45 OPEN someone false someone "$B" "$X"; run --issue 12 --branch "$B"; result "continue $B"; }
reasons_after_own_pr() { own_pr; git branch fix/12-b main; git config branch.fix/12-b.remote origin; git config branch.fix/12-b.merge refs/pull/45/head; run --issue 12 --branch fix/12-b --agreed; result 'ask-owner fix/12-b'; shows 'follows refs/pull/45/head'; }
two_own() { own; git switch -q -c fix/12-other main; commit o o1; i12; result ask-which; }

# -------------------------------------------------------------------- matching

nothing() { i12; result none; hides candidate; }
whole_number() { git switch -q -c feat/issue-123-x main; commit x w1; git branch feat/112 main; theirs; pr 45 OPEN mate false Acme other "$X" 'Closes #123, see #12'; i12; result none; hides candidate; }
refs_in_body() { theirs; stranger git push -q origin HEAD:refs/heads/other; pr 45 OPEN mate false Acme other "$X" 'Refs #11, #12' epic/x; i12; result 'ask-teammate 45'; shows 'link: refs issue 12'; }
version_in_name() { git switch -q -c release/12.0 main; commit x w1; i12; result none; shows '^name-only: release/12.0$'; }
number_in_name() { git branch chore/node-12 main; i12; result none; shows '^name-only: chore/node-12$'; }
issue_closed() { echo CLOSED > "$D/issue"; i12; result 'closed 12'; }
limit_shown() { theirs; pr 1 OPEN mate false Acme a "$X" x; pr 2 OPEN mate false Acme b "$X" x; export DEVFLOW_PR_LIMIT=2; i12; unset DEVFLOW_PR_LIMIT; result none; shows 'LIMIT REACHED'; }
no_gh() { own; export NO_GH=1; i12; unset NO_GH; result "unknown $B"; }
TOOLS='awk cat comm cp cut git grep head mktemp mv rm sed sort tail tr'
only_tools() { mkdir "$D/tools"; for c in "$SH" $TOOLS; do ln -s "$(command -v "$c")" "$D/tools/"; done; } # and nothing else
tool_missing() { # each one stops the script, which could otherwise lose a reason
    own; only_tools; for c in $TOOLS; do
        mv "$D/tools/$c" "$D/kept"; OUT=$(PATH="$D/tools" "$D/tools/${SH##*/}" "$SCRIPT" --issue 12 2> "$D/err"); RC=$?; mv "$D/kept" "$D/tools/$c"
        [ "$RC" = 2 ] && [ -z "$OUT" ] && grep -q "^existing-work: $c is not installed" "$D/err" || fail "without $c: exit $RC: $OUT"
    done
}
gh_fails_on_github() { # a failure of gh could hide a pull request, unless there is no gh
    mkdir "$D/github"; mv "$D/acme" "$D/github/"; git remote set-url origin "$D/github/acme/app.git"; export NO_GH=1; i12; result unknown; shows '^reason: gh cannot answer.*"gh auth login", or check the network'; hides 'git command failed'; unset NO_GH
    only_tools
    OUT=$(PATH="$D/tools" "$SH" "$SCRIPT" --issue 12 2> "$D/err"); RC=$?; result none; shows '^prs: not read'
}
no_network() { own; git remote set-url origin "$D/nowhere/app.git"; run --issue 12 --remote origin; result unknown; shows '^fetch: failed'; }
bad_arguments() { for a in '--branch -x' '--base -x --issue 12' '--issue 12x' '--issue' '--what 1' '' '--branch a..b' '--issue 12 --agreed'; do run $a; [ "$RC" = 2 ] || fail "'$a': exit $RC"; [ -z "$OUT" ] || fail "'$a' printed: $OUT"; done; }
odd_names() { n="feat/issue-12-\$(id)-\`id\`-'q'\"|&"; git switch -q -c "$n" main; commit x w1; git push -q origin "$n"; i12; result "continue $n"; }

CASES="own_plain own_worktree own_rebased own_base_merged own_pulled_back own_tracks_main own_rebase_edit own_conflicts own_slow_hook picked_on_purpose own_split own_25_days own_80_days own_100_days
in_submodule submodule_worktree submodule_review separate_git_dir bare_main linked_elsewhere fork_clone small_clones base_cut_off base_not_fetched odd_path short_urls remote_without_url remote_named_like_branch usual_settings
 own_signed hostile_own hostile_theirs
signed_base signed_agreed cannot_list start_expired middle_expired end_expired reset_expired own_rebased_expired named_finish from_a_fork fork_branch_name
pr_by_hand pr_merged_in commit_on_top fast_forwarded amended_after rebased_by_user from_rebased reset_and_back force_moved cherry_pick_ff rebase_i_unchanged
rebase_onto_theirs branch_named_pick log_text_only mailed_patch other_author follows_pull_ref follows_url no_reflog other_machine only_on_origin stacked worktree_gone
own_under_theirs own_around_theirs own_over_theirs own_and_picked own_and_amended own_amended own_amended_below own_amended_beside own_two_ends own_merge_of_theirs own_rebase_of_theirs own_other_mail own_no_reflog own_text_only own_is_head own_on_own_pr own_hostile own_many own_new_branch own_only_informs own_call_fails
base_shadowed base_shadowed_tag base_is_a_pr base_given
dirty_worktree dirty_main squash_waiting rebase_stopped cherry_pick_stopped locked index_lock folder_missing not_a_checkout configured_hooks diverged behind stashed review_worktree runs_nothing changes_nothing
pr_own pr_own_by_number pr_own_by_branch pr_own_not_local fork_main pr_from_base_main pr_from_their_fork pr_moved pr_bot_commit pr_teammate_commit stranger_on_own_pr
pr_merged pr_closed branch_merged bot_pr_and_own bot_pr_only stranger_pr stranger_same_name teammate_pr two_own
agreed_remote agreed_unpushed agreed_teammate agreed_other_pr agreed_bot_commit agreed_not_enough
pr_other_local_name named_pr named_branch not_fetched named_new named_fork_branch named_same_name reasons_after_own_pr
nothing whole_number refs_in_body version_in_name number_in_name issue_closed limit_shown no_gh gh_fails_on_github tool_missing no_network bad_arguments odd_names
failures_nothing failures_no_gh failures_renamed failures_pushed failures_rebased failures_no_reflog failures_rebase failures_by_branch failures_separate failures_stash failures_merged failures_pr failures_only_remote failures_by_hand failures_expired failures_agreed failures_follows failures_shadow failures_author failures_stopped failures_bot failures_dirty odd_line odd_count"


# ------------------------------------------------------------- rules taken out

# Each rule is a sed program that takes it out of the script
rule() {
    case $1 in
        no_fast_forward) echo "s/ | grep -Eiv 'fast-forward\\$'//; s/ | grep -Eiqv 'fast-forward\\$'/ | grep -q ./" ;;
        exact_text) echo "s/^creates=.*/creates='(commit|cherry-pick|revert|rebase|pull|merge)'/" ;;
        mail_is_not_ours) echo "s/|cherry-pick: |revert: /|cherry-pick: |am: |revert: /" ;;
        same_second) echo 's/t == \$2 {/1 {/' ;;
        made_here) echo 's/^    comm -23 .*/    : >"$tmp\/foreign"/' ;;
        start_and_reset) echo 's/elif \[ -s "\$tmp\/before" \]; then echo.*/elif true; then :/' ;;
        parents_known) echo 's/\[ -z "\$parent" \] ||/true ||/' ;;
        rebase_adds_nothing) echo 's/\[ "\${new:-1}" -le "\${had:-0}" \] ||/true ||/' ;;
        tip_known) echo 's/\[ ! -s "\$tmp\/log" \] || \[ "\$(brings "refs/true || [ "$(brings "refs/' ;;
        real_finish) echo 's/^finishes=.*/finishes="(finish)"/' ;;
        signatures) echo 's/-c log.showSignature=false //; s/ --no-show-signature//' ;;
        encoding) echo 's/ -c i18n.logOutputEncoding=UTF-8//' ;;
        plain_status) echo 's/status --porcelain --untracked-files=normal/status/' ;;
        no_is_not_failure) echo 's/\[ "\$rc" -le 1 \] ||/true ||/' ;;
        shape) echo 's/! grep -Evq .\^\[0-9a-f\]+ .*/:/' ;;
        failures) echo 's/echo [a-z-]* >>"\$tmp\/broken"/:/g' ;;
        fork_warning) echo 's/echo "it has commits that are on no branch/: "/' ;;
        named_first) echo 's/^if grep -q "^\[0-9\].*/cp "$tmp\/found" "$tmp\/decide"/' ;;
        versions) echo 's/^whole=.*/whole="$n([^0-9]|\\$)"/' ;;
        whole_history) echo "s/^            printf '%s.n' \"\\\$c\" >>\"\\\$tmp\\/tips\"/            :/" ;;
        pull_request_heads) echo 's/^    awk .NR == FNR { all.*/    :/' ;;
        other_authors) echo 's/\*) echo "commit \$c has another/*) : "commit $c has another/' ;;
        reflog_needed) echo 's/|| echo "the branch has no reflog.*/|| :/' ;;
        pull_ref) echo 's/refs\/pull\/\*) echo/refs\/pull\/*) :/' ;;
        known_remote) echo 's/is_remote "\$r" || echo/is_remote "$r" || :/' ;;
        base_not_shadowed) echo 's/! asks show-ref --verify --quiet "\$ref"/true/' ;;
        base_is_a_branch) echo 's/if \[ -z "\$h" \]; then echo.*/if false; then :/; s/elif \[ "\$h" != .*/fi/' ;;
        no_hooks) echo 's/-c core.hooksPath=\/dev\/null //' ;;
        status_after_ownership) echo 's/^        say "  checkout: \$path"/&; git -C "$path" status --porcelain >\/dev\/null/' ;;
        no_prune) echo 's/ --no-prune//' ;;
        squash) echo 's/|| state=squash/|| :/' ;;
        rebase) echo "s/state='a rebase is in progress'/:/" ;;
        cherry_pick) echo "s/|| state='a cherry-pick is in progress'/|| :/" ;;
        index_lock) echo "s/|| state='index.lock exists'/|| :/" ;;
        locked) echo "s/|| state='the worktree is locked'/|| :/" ;;
        review_folder) echo '/review-pr-\*) state=/d' ;;
        whose_changes) echo 's/^        where=elsewhere/        where=own/' ;;
        diverged) echo 's/if \[ "\$ahead" -gt 0 \] && \[ "\$behind" -gt 0 \]/if false/' ;;
        whose_fork) echo 's/if \[ "\$head" != "\$repo" \] && .*/if false; then/' ;;
        not_the_base) echo 's/if \[ "\$head" = "\$repo" \] && { .*/if false; then/' ;;
        head_did_not_move) echo 's/elif \[ "\$(remote_head "\$hr" .*/fi/' ;;
        bot_commits) echo "s/grep -F '\\[bot\\]'/grep -F '[nobody]'/" ;;
        bots) echo 's/elif \[ "\$bot" = true \]; then/elif false; then/; s/elif \[ "\$bot" != false \] .*/elif false; then :/' ;;
        two_candidates) echo 's/result: ask-which"/result: none"/' ;;
        not_settled) echo "s/^others=.*/others='^nothing'/" ;;
        whole_numbers) echo 's/^whole=.*/whole=$n/' ;;
        limit) echo 's/, LIMIT REACHED/,/' ;;
        gh_needed) echo 's/\[ "\$read_prs" = yes \] || echo "gh cannot/true || echo "gh cannot/' ;;
        remote_commit_needed) echo 's/ echo cat-file >>"\$tmp\/broken"; fi/ fi/' ;;
        local_name) echo 's/^    awk -F .*"\$tmp\/upstreams" && return$/    :/' ;;
        git_folder) echo '/is not a checkout any more/d' ;;
        tools_needed) echo '/^for c in awk /d' ;;
        gh_hides) echo 's/then echo gh >>"\$tmp\/broken"; fi/then :; fi/' ;;
        branches_read) echo 's/|| echo for-each-ref >>"\$tmp\/broken"/|| :/' ;;
        checkout_read) echo 's/; echo rev-parse >>"\$tmp\/broken"$//' ;;
        own_hooks) echo 's/^    export "GIT_CONFIG_KEY_.*/    :/' ;;
        numbers_only) echo "s/'' | \\*\\[!0-9\\]\\*) found/'') found/" ;;
        main_root) echo 's/^if \[ "\$(sed -n 2p .*/if false; then/' ;;
        own_file) echo 's/"\$tmp\/listed"/"$tmp\/names"/' ;;
        real_remotes) echo 's/ \[ \$? -ne 1 \] || continue$/ :/' ;;
        own_plain_only) echo 's/(\$4 == "commit:" ||/($4 ~ \/^(commit:|cherry-pick|rebase)\/ ||/' ;;
        own_amend) echo 's/ || \$4 " " \$5 == "commit (initial):"/ || $4 ~ \/^commit\/ \&\& $5 != "(merge):"/' ;;
        own_mail) echo 's/ || f\[3\] != email || f\[4\] != email//' ;;
        own_second) echo 's/if (t == \$2 \&\& (/if ((/' ;;
        own_reach) echo 's/) clean = 0$/) clean = 1/' ;;
        own_one_end) echo 's/ \&\& ends != 2//' ;;
        own_not_head) echo 's/ \&\& last != head//' ;;
        own_no_second_pr) echo 's/own_commits "\$lb" "\$pbase" no/own_commits "$lb" "$pbase" yes/' ;;
        own_as_text) echo 's/"\$tmp\/log" "\$tmp\/range" | clean/"$tmp\/log" "$tmp\/range"/' ;;
        own_short) echo 's/%<(100,trunc)%s/%s/' ;;
        own_info) echo 's/^own_commits() (/& echo rev-list >>"$tmp\/broken";/' ;;
        fork_name) echo 's/print "it has the name of/x = "it has the name of/' ;;
        named_is_ours) echo 's/ || \[ -z "\$hr" \]; }; } || named=yes/; }; } || named=yes/' ;;
        fetch_needed) echo '/without the network/d; s/^    : >"\$tmp\/ls/    :; : >"$tmp\/ls/' ;;
        *) return 1 ;;
    esac
}

# <case>: the rules that catch it. Without all of them together, the case must fail.
PROOFS="
pr_by_hand: made_here start_and_reset
pr_merged_in: made_here
commit_on_top: made_here start_and_reset
fast_forwarded: pull_request_heads
amended_after: made_here start_and_reset
rebased_by_user: made_here start_and_reset
from_rebased: start_and_reset
reset_and_back: whole_history start_and_reset
force_moved: start_and_reset
cherry_pick_ff: no_fast_forward
rebase_i_unchanged: exact_text no_fast_forward start_and_reset
rebase_onto_theirs: exact_text
branch_named_pick: no_fast_forward
log_text_only: same_second
mailed_patch: mail_is_not_ours
other_author: other_authors
follows_pull_ref: pull_ref
follows_url: known_remote
no_reflog: reflog_needed
other_machine: made_here start_and_reset
base_shadowed: base_not_shadowed
base_shadowed_tag: base_not_shadowed
base_is_a_pr: base_is_a_branch
squash_waiting: squash
rebase_stopped: rebase
cherry_pick_stopped: cherry_pick
index_lock: index_lock
locked: locked
review_worktree: review_folder
dirty_main: whose_changes
diverged: diverged
runs_nothing: no_hooks
runs_nothing: status_after_ownership
changes_nothing: no_prune
pr_from_their_fork: whose_fork
pr_from_base_main: not_the_base
pr_moved: head_did_not_move
pr_bot_commit: bot_commits
bot_pr_only: bots
two_own: two_candidates
agreed_not_enough: not_settled
whole_number: whole_numbers
version_in_name: versions
signed_base: signatures failures start_and_reset tip_known
signed_agreed: signatures failures
own_signed: signatures
hostile_own: plain_status
hostile_theirs: encoding
cannot_list: failures
odd_line: shape failures
odd_count: numbers_only
failures_follows: no_is_not_failure
start_expired: parents_known
middle_expired: parents_known tip_known
end_expired: tip_known
reset_expired: rebase_adds_nothing
named_finish: real_finish
from_a_fork: fork_warning
named_pr: named_first
named_branch: named_first
reasons_after_own_pr: named_first
limit_shown: limit
no_gh: gh_needed
no_network: fetch_needed
pr_other_local_name: local_name
not_a_checkout: git_folder
in_submodule: main_root
submodule_review: main_root
separate_git_dir: main_root
remote_without_url: real_remotes
remote_named_like_branch: own_file
own_and_picked: own_plain_only
own_and_amended: own_amend own_mail
own_amended_below: own_amend
own_amended_beside: own_amend
own_other_mail: own_mail
own_text_only: own_second
own_merge_of_theirs: own_reach
own_two_ends: own_one_end
own_is_head: own_not_head
own_on_own_pr: own_no_second_pr
own_hostile: own_as_text own_short
own_only_informs: own_info
gh_fails_on_github: gh_hides
tool_missing: tools_needed
failures_renamed: branches_read
failures_rebase: checkout_read
fork_branch_name: fork_name
named_fork_branch: named_is_ours
not_fetched: remote_commit_needed
"

# Only a git with hooks in the configuration can prove that they are turned off
if (cd "$ROOT" && git init -q hooks && cd hooks && git config hook.a.event reference-transaction && git config hook.a.command 'echo x >> ../ran; true' && git commit -q --allow-empty -m x && [ -e ../ran ]) 2> /dev/null; then
    PROOFS="${PROOFS}configured_hooks: own_hooks
"
else NOTE='left out: the proof of configured_hooks, because this git has no hooks in the configuration'; fi

check() ( BAD=0; setup; "$1"; exit "$BAD" )

# prove <number>: take the rules of that line of PROOFS out, and expect its case to fail
prove() {
    IFS=: read -r c rules <<< "$(sed -n "$1p" <<< "$PROOFS")"
    whole=$SCRIPT SCRIPT=$ROOT/without.sh; cp "$whole" "$SCRIPT"
    for r in $rules; do
        sed "$(rule "$r")" "$SCRIPT" > "$ROOT/next.sh"
        ! cmp -s "$SCRIPT" "$ROOT/next.sh" || { echo "WEAK  the rule $r is not in the script"; return; }
        mv "$ROOT/next.sh" "$SCRIPT"
    done
    if ! "$SH" -n "$SCRIPT" 2> /dev/null; then echo "WEAK  $c without:$rules is not a valid script"
    elif QUICK=1 check "$c" > /dev/null 2>&1; then echo "WEAK  $c still passes without:$rules"
    else echo "ok    $c fails without:$rules"; fi
}

case ${1:-} in
    --case) if out=$(check "$2" 2>&1); then echo "ok    $2"; else printf 'FAIL  %s\n%s\n' "$2" "$out"; fi > "$3/case.$2"; exit ;;
    --proof) prove "$2" > "$3/proof.$2"; exit ;;
    --quick) echo "left out: $(printf '%s\n' $CASES | grep -c ^failures_) failures_ cases"
        CASES=$(printf '%s\n' $CASES | grep -v ^failures_) PROOFS=$(grep -v ^failures_ <<< "$PROOFS") ;;
    ?*) for c in "$@"; do echo "== $c"; SHOW=1 check "$c" && echo "ok"; done; exit ;;
esac

# Every case and every proof writes a file of its own, and a missing one is an error
R=$ROOT/results; mkdir "$R"; export SCRIPT SH SITES=$R
PROOF_LINES=$(grep -n . <<< "$PROOFS" | cut -d : -f 1)
cores=$(getconf _NPROCESSORS_ONLN 2> /dev/null) || cores=2
JOBS=${JOBS:-$((cores > 1 ? cores - 1 : 1))}
{ printf -- '--case %s\n' $(printf '%s\n' $CASES | grep ^failures_) $(printf '%s\n' $CASES | grep -v ^failures_); printf -- '--proof %s\n' $PROOF_LINES; } | xargs -P "$JOBS" -L 1 bash -c 'bash "$0" "$2" "$3" "$1"' "$0" "$R"
missing=0
for f in $(printf 'case.%s ' $CASES) $(printf 'proof.%s ' $PROOF_LINES); do
    if [ -s "$R/$f" ]; then cat "$R/$f"; else missing=$((missing + 1)); echo "MISSING  $f"; fi
done
[ -z "${NOTE:-}" ] || echo "$NOTE"
failed=$(cat "$R"/case.* | grep -c '^FAIL  ') weak=$(cat "$R"/proof.* | grep -c '^WEAK  ')
echo "$(wc -w <<< "$CASES" | tr -d ' ') cases, $failed failed"
echo "$(wc -w <<< "$PROOF_LINES" | tr -d ' ') proofs, $weak weak"
[ "$missing" = 0 ] || echo "$missing results missing"
# Each line of the script with a git or gh command must have failed in a failures_ case
bare=0
if [ "${1:-}" != --quick ]; then
    listed=$(mark | grep -o 'at [0-9][0-9]* ' | cut -d ' ' -f 2 | sort -un)
    for l in $listed; do grep -qx "$l" "$R"/sites.* || { bare=$((bare + 1)); echo "NOT COVERED  line $l: $(sed -n "${l}p" "$SCRIPT")"; }; done
    echo "$(wc -w <<< "$listed" | tr -d ' ') lines with git or gh commands, $bare not covered"
fi
[ "$failed$weak$missing$bare" = 0000 ]
