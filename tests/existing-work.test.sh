#!/bin/bash
# Tests of skills/devflow/assets/scripts/existing-work.sh with real git, local
# repositories, and a fake gh. Needs git, jq, and dash. It uses no network, no
# model, and no real account.
#
#   bash tests/existing-work.test.sh            every case, then every rule taken out
#   bash tests/existing-work.test.sh <case>...  only these cases, with their output
#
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

run() { OUT=$(PATH="$ROOT/bin:$PATH" "$SH" "$SCRIPT" "$@" 2>"$D/err"); RC=$?; [ -z "${SHOW:-}" ] || { printf '%s\n' "$OUT"; cat "$D/err"; }; }
fail() { echo "    $*"; BAD=1; }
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
no_reflog() { own; rm ".git/logs/refs/heads/$B"; i12; result "ask-owner $B"; shows 'no reflog'; }
other_machine() { own; git push -q origin "$B"; git clone -q "$D/acme/app.git" "$D/second"; cd "$D/second" || exit 1; git switch -q "$B"; i12; result "ask-owner $B"; }
only_on_origin() { own; git push -q origin "$B"; git switch -q main; git branch -qD "$B"; i12; result "ask-owner $B"; shows 'only on origin'; shows 'checkout: none'; }
stacked() { git switch -q -c other main; commit o o1; git switch -q -c "$B"; commit x w1; i12; result "ask-owner $B"; }
worktree_gone() { worktree; (cd "$W" && commit x w1); commit m m1; git push -q origin main; (cd "$W" && git rebase -q main); git worktree remove "$W"; i12; result "ask-owner $B"; }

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
two_own() { own; git switch -q -c fix/12-other main; commit o o1; i12; result ask-which; }

# -------------------------------------------------------------------- matching

nothing() { i12; result none; hides candidate; }
whole_number() { git switch -q -c feat/issue-123-x main; commit x w1; git branch feat/112 main; theirs; pr 45 OPEN mate false Acme other "$X" 'Closes #123, see #12'; i12; result none; hides candidate; }
refs_in_body() { theirs; stranger git push -q origin HEAD:refs/heads/other; pr 45 OPEN mate false Acme other "$X" 'Refs #11, #12' epic/x; i12; result 'ask-teammate 45'; shows 'link: refs issue 12'; }
number_in_name() { git branch chore/node-12 main; i12; result none; shows '^name-only: chore/node-12$'; }
issue_closed() { echo CLOSED > "$D/issue"; i12; result 'closed 12'; }
limit_shown() { theirs; pr 1 OPEN mate false Acme a "$X" x; pr 2 OPEN mate false Acme b "$X" x; export DEVFLOW_PR_LIMIT=2; i12; unset DEVFLOW_PR_LIMIT; result none; shows 'LIMIT REACHED'; }
no_gh() { own; export NO_GH=1; i12; unset NO_GH; result "unknown $B"; }
no_network() { own; git remote set-url origin "$D/nowhere/app.git"; run --issue 12 --remote origin; result unknown; shows '^fetch: failed'; }
bad_arguments() { for a in '--branch -x' '--base -x --issue 12' '--issue 12x' '--issue' '--what 1' '' '--branch a..b' '--issue 12 --agreed'; do run $a; [ "$RC" = 2 ] || fail "'$a': exit $RC"; [ -z "$OUT" ] || fail "'$a' printed: $OUT"; done; }
odd_names() { n="feat/issue-12-\$(id)-\`id\`-'q'\"|&"; git switch -q -c "$n" main; commit x w1; git push -q origin "$n"; i12; result "continue $n"; }

CASES="own_plain own_worktree own_rebased own_base_merged own_pulled_back own_tracks_main own_rebase_edit own_conflicts own_slow_hook picked_on_purpose
pr_by_hand pr_merged_in commit_on_top fast_forwarded amended_after rebased_by_user from_rebased reset_and_back force_moved cherry_pick_ff rebase_i_unchanged
rebase_onto_theirs branch_named_pick log_text_only mailed_patch other_author follows_pull_ref follows_url no_reflog other_machine only_on_origin stacked worktree_gone
base_shadowed base_shadowed_tag base_is_a_pr base_given
dirty_worktree dirty_main squash_waiting rebase_stopped cherry_pick_stopped locked index_lock folder_missing diverged behind stashed review_worktree runs_nothing changes_nothing
pr_own pr_own_by_number pr_own_by_branch pr_own_not_local fork_main pr_from_base_main pr_from_their_fork pr_moved pr_bot_commit pr_teammate_commit stranger_on_own_pr
pr_merged pr_closed branch_merged bot_pr_and_own bot_pr_only stranger_pr stranger_same_name teammate_pr two_own
agreed_remote agreed_unpushed agreed_teammate agreed_other_pr agreed_bot_commit agreed_not_enough
nothing whole_number refs_in_body number_in_name issue_closed limit_shown no_gh no_network bad_arguments odd_names"


# ------------------------------------------------------------- rules taken out

# Each rule is a sed program that takes it out of the script
rule() {
    case $1 in
        no_fast_forward) echo "s/ | grep -Eiv 'fast-forward\\$'//; s/ | grep -Eiqv 'fast-forward\\$'/ | grep -q ./" ;;
        exact_text) echo "s/^creates=.*/creates='(commit|cherry-pick|revert|rebase|pull|merge)'/" ;;
        mail_is_not_ours) echo "s/|cherry-pick: |revert: /|cherry-pick: |am: |revert: /" ;;
        same_second) echo 's/t == \$2 {/1 {/' ;;
        made_here) echo 's/^    comm -23 .*/    : >"$tmp\/foreign"/' ;;
        start_and_reset) echo 's/\*) \[ -z "\$({ echo/*) true || [ -z "$({ echo/' ;;
        whole_history) echo "s/^            printf '%s.n' \"\\\$c\" >>\"\\\$tmp\\/tips\"/            :/" ;;
        pull_request_heads) echo 's/^    join .*/    :/' ;;
        other_authors) echo 's/\*) echo "commit \$c has another/*) : "commit $c has another/' ;;
        reflog_needed) echo 's/|| echo "the branch has no reflog/|| : "the branch has no reflog/' ;;
        pull_ref) echo 's/refs\/pull\/\*) echo/refs\/pull\/*) :/' ;;
        known_remote) echo 's/is_remote "\$r" || echo/is_remote "$r" || :/' ;;
        base_not_shadowed) echo 's/! g show-ref --verify --quiet "\$ref"/true/' ;;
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
        whole_numbers) echo 's/(\[^0-9\]|\\\$)//g' ;;
        limit) echo 's/, LIMIT REACHED/,/' ;;
        gh_needed) echo 's/\[ "\$read_prs" = yes \] || echo "gh cannot/true || echo "gh cannot/' ;;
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
limit_shown: limit
no_gh: gh_needed
no_network: fetch_needed
"

check() ( BAD=0; setup; "$1"; exit "$BAD" )

if [ $# -gt 0 ]; then
    for c in "$@"; do echo "== $c"; SHOW=1 check "$c" && echo "ok"; done; exit
fi

failed=0 total=0
for c in $CASES; do
    total=$((total + 1))
    if out=$(check "$c" 2>&1); then echo "ok    $c"; else failed=$((failed + 1)); printf 'FAIL  %s\n%s\n' "$c" "$out"; fi
done
echo "$total cases, $failed failed"

weak=0 proofs=0 whole=$SCRIPT
while IFS=: read -r c rules; do
    [ -n "$c" ] || continue
    proofs=$((proofs + 1)); SCRIPT=$ROOT/without.sh; cp "$whole" "$SCRIPT"
    for r in $rules; do
        sed "$(rule "$r")" "$SCRIPT" > "$ROOT/next.sh"
        cmp -s "$SCRIPT" "$ROOT/next.sh" && { weak=$((weak + 1)); echo "WEAK  the rule $r is not in the script"; }
        mv "$ROOT/next.sh" "$SCRIPT"
    done
    if ! "$SH" -n "$SCRIPT" 2> /dev/null; then weak=$((weak + 1)); echo "WEAK  $c without:$rules is not a valid script"
    elif check "$c" > /dev/null 2>&1; then weak=$((weak + 1)); echo "WEAK  $c still passes without:$rules"
    else echo "ok    $c fails without:$rules"; fi
done <<< "$PROOFS"
echo "$proofs proofs, $weak weak"
[ "$failed$weak" = 00 ]
