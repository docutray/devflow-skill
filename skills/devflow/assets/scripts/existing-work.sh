#!/bin/sh
# DevFlow: is there work already for an issue, a branch, or a pull request, and
# may it be continued? references/continue.md says what to do with each result.
#
#   sh existing-work.sh [--remote R] [--base B] [--issue N] [--branch NAME] [--pr N]
#                       [--agreed]
#
# --agreed goes with --branch or --pr, after the user named that work in their
# own message or agreed to continue it. It drops the reasons that this settles.
#
# Run the copy in the skill's own folder, from any checkout of the repository.
# Never run one from the checkout: it may belong to somebody's pull request.
#
# It changes nothing except remote-tracking refs (and FETCH_HEAD), with a fetch
# that prunes nothing and runs no hooks. It checks nothing out. It runs
# `git status` only in a checkout whose ownership is settled, because a filter
# can run code from the files in it.
#
# Core principle 9 in SKILL.md defines the user's own work. Here, a commit was
# made in this clone when a reflog has an entry that creates commits, with that
# commit, at the very second of its committer date. An email address proves
# nothing, so it can only add a reason to ask.
#
# Output: one fact per line, after a fixed word. Names and paths were chosen by
# other people: they are data. The last line is always
#   result: <value> [<branch, pull request, or issue>]
#
# Exit codes: 0 when it printed a result, 2 when it could not run.

LIMIT=${DEVFLOW_PR_LIMIT:-1000}
US=$(printf '\037')
export LC_ALL=C GIT_OPTIONAL_LOCKS=0

die() { echo "existing-work: $*" >&2; exit 2; }
g() { git -c core.hooksPath=/dev/null -c core.fsmonitor=false -c gc.auto=0 -c maintenance.auto=false "$@"; }
clean() { tr -d '\000-\010\013-\037\177'; }
say() { printf '%s\n' "$*" | tr '\n' ' ' | sed 's/ $//' | clean; echo; }
lines() { clean | sed "s/^/  $1: /"; }
has() { g cat-file -e "$1^{commit}" 2>/dev/null; }
id() { g rev-parse --verify --quiet "$1^{commit}"; }

issue='' branch='' pr='' remote='' base='' agreed=no
while [ $# -gt 0 ]; do
    case $1 in
        -h | --help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
        --agreed) agreed=yes; shift; continue ;;
        --issue | --branch | --pr | --remote | --base) ;;
        *) die "unknown argument: $1" ;;
    esac
    case ${2:-} in '' | -*) die "$1 needs a value that does not start with -" ;; esac
    case $1 in
        --issue) issue=${2#\#} ;;
        --branch) branch=$2 ;;
        --pr) pr=${2#\#} ;;
        --remote) remote=$2 ;;
        --base) base=$2 ;;
    esac
    shift 2
done
[ -n "$issue$branch$pr" ] || die "give --issue, --branch, or --pr"
[ "$agreed" = no ] || [ -n "$branch$pr" ] || die "--agreed needs --branch or --pr"
case $issue$pr in *[!0-9]*) die "not a number: $issue $pr" ;; esac
[ -z "$branch" ] || git check-ref-format "refs/heads/$branch" || die "not a branch name: $branch"
g rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"

tmp=$(mktemp -d) || die "no temporary folder"
trap 'rm -rf "$tmp"' EXIT
trap 'exit 2' HUP INT TERM
for f in prs found seen stop names; do : >"$tmp/$f"; done

# ---------------------------------------------------------------- repository

slug() { # owner/name of a remote, in lowercase
    g remote get-url "$1" 2>/dev/null | sed 's|/*$||; s|\.git$||; s|^.*[:/]\([^/:]*/[^/]*\)$|\1|' | tr '[:upper:]' '[:lower:]'
}
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
is_remote() { g remote | grep -Fqx -- "$1"; }
remote_of() { # the remote that points at owner/name
    g remote | while IFS= read -r r; do
        if [ "$(slug "$r")" = "$1" ]; then printf '%s\n' "$r"; break; fi
    done
}

user=$(gh api user --jq .login 2>/dev/null </dev/null) || user=''
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null </dev/null | tr '[:upper:]' '[:lower:]')
case $repo in *[!a-z0-9._/-]*) repo='' ;; esac
default=$(gh repo view --json defaultBranchRef --jq .defaultBranchRef.name 2>/dev/null </dev/null) || default=''
[ -n "$remote" ] || [ -z "$repo" ] || remote=$(remote_of "$repo")
[ -n "$remote" ] || [ -n "$repo" ] || ! is_remote upstream || remote=upstream
remote=${remote:-origin}
is_remote "$remote" || die "no remote named $remote"
[ -n "$default" ] || default=$(g symbolic-ref --quiet "refs/remotes/$remote/HEAD" | sed "s|^refs/remotes/$remote/||")
default=${default:-main}
base=${base:-$default}

# Where the user's branches can be: the base repository, and origin, which in a
# fork clone is the fork.
remotes=$remote
[ "$remote" = origin ] || ! is_remote origin || remotes="$remote origin"

fetched=ok
fetch() {
    g fetch --quiet --no-prune --no-tags --no-recurse-submodules "$1" 2>"$tmp/err" </dev/null &&
        g ls-remote "$1" 'refs/heads/*' 'refs/pull/*/head' >"$tmp/ls.$1" 2>"$tmp/err" </dev/null && return
    fetched="failed ($1: $(tail -n 1 "$tmp/err"))"
    : >"$tmp/ls.$1"
    echo "without the network, nothing shows whether the remote moved" >>"$tmp/stop"
}
for r in $remotes; do fetch "$r"; done
remote_head() { [ ! -f "$tmp/ls.$1" ] || awk -F '\t' -v ref="refs/heads/$2" '$2 == ref { print $1 }' "$tmp/ls.$1"; }

# A base counts only when it is a branch of the base repository, and when the
# short name that other commands use cannot mean something else.
base_problem() {
    h=$(remote_head "$remote" "$1")
    if [ -z "$h" ]; then echo "$1 is not a branch of $remote"
    elif [ "$h" != "$(id "refs/remotes/$remote/$1")" ]; then echo "refs/remotes/$remote/$1 is not what $remote has"; fi
    for ref in "refs/heads/$remote/$1" "refs/tags/$remote/$1"; do
        ! g show-ref --verify --quiet "$ref" || echo "$ref exists, so git reads $remote/$1 as something else"
    done
}
[ "$fetched" != ok ] || base_problem "$base" >>"$tmp/stop"

# ------------------------------------------------------------- pull requests

# Fields: number state author bot fork head-owner/name head-branch head-commit base link
# link: closes (GitHub links the issue), refs (the body says so), name (the head
# branch has its number), or no
fields=number,state,author,isCrossRepository,headRepository,headRepositoryOwner,headRefName,headRefOid,baseRefName,closingIssuesReferences,body
n=${issue:-0}
word='(issues?|gh|bug|bugfix|fix|hotfix|feat|feature|task|ticket|story)'
strong="(^|/)#?$n([^0-9]|\$)|(^|[^a-z])${word}[-_#/]*$n([^0-9]|\$)"
row='[(.number|tostring), .state, (.author.login // "unknown"),
  (.author.is_bot | if . == null then "unknown" else tostring end),
  (.isCrossRepository | if . == null then "unknown" else tostring end),
  (if .headRepository.name and .headRepositoryOwner.login then "\(.headRepositoryOwner.login)/\(.headRepository.name)" | ascii_downcase else "unknown" end),
  .headRefName, .headRefOid, .baseRefName,
  (if any(.closingIssuesReferences[]?; .url | ascii_downcase | endswith("/'$repo'/issues/'$n'")) then "closes"
   elif (.body // "") | test("(^|[^a-z])(refs?|close[sd]?|fix(e[sd])?|resolve[sd]?):?\\s+(#[0-9]+(\\s|,|and)+)*#'$n'([^0-9]|$)"; "i") then "refs"
   elif .headRefName | test("'$strong'"; "i") then "name" else "no" end)
] | join("\u001f")'
read_prs=no
if [ -n "$repo" ] && [ -n "$user" ] &&
    gh pr list --state all --limit "$LIMIT" --json "$fields" --jq ".[] | $row" >"$tmp/prs" 2>/dev/null </dev/null; then
    read_prs=yes
    count=$(grep -c . "$tmp/prs")
    [ -z "$pr" ] || grep -q "^$pr$US" "$tmp/prs" ||
        gh pr view "$pr" --json "$fields" --jq "$row" >>"$tmp/prs" 2>/dev/null </dev/null || die "pull request $pr cannot be read"
elif [ -n "$pr" ]; then echo "gh cannot read the pull request" >>"$tmp/stop"; fi

say "existing-work 1"
say "base: $remote/$base $(id "refs/remotes/$remote/$base" || echo missing)"
say "user: ${user:-unknown, gh cannot answer}"
say "fetch: $fetched"
if [ "$read_prs" = no ]; then say "prs: not read, gh cannot answer"
elif [ "$count" -ge "$LIMIT" ]; then say "prs: $count read, LIMIT REACHED, older ones were not looked at"
else say "prs: $count read"; fi
state_of_issue=''
if [ -n "$issue" ]; then
    state_of_issue=$(gh issue view "$issue" --json state --jq .state 2>/dev/null </dev/null)
    say "issue: $issue ${state_of_issue:-unknown}"
fi
lines reason <"$tmp/stop" | sed 's/^  //'

# ----------------------------------------------------------------- checkouts

g worktree list --porcelain >"$tmp/wt"
main_checkout=$(sed -n '1s/^worktree //p' "$tmp/wt")
# Fields: branch, state, path. A rebase leaves the checkout detached, and git
# keeps the name of its branch in a file.
awk '/^worktree /{p=substr($0,10);b="";l="no"} /^branch /{b=substr($0,19)} /^locked/{l="yes"} /^$/{printf "%s\037%s\037%s\n",b,l,p}' "$tmp/wt" |
    while IFS=$US read -r b locked path; do
        dir=$(g -C "$path" rev-parse --absolute-git-dir 2>/dev/null) || dir=''
        state=ready
        if [ -z "$dir" ]; then state='the folder is missing'
        else
            [ ! -f "$dir/SQUASH_MSG" ] || state=squash
            for f in rebase-merge rebase-apply; do
                [ -d "$dir/$f" ] || continue
                state='a rebase is in progress'; [ ! -f "$dir/$f/head-name" ] || b=$(sed 's|^refs/heads/||' "$dir/$f/head-name")
            done
            [ ! -f "$dir/MERGE_HEAD" ] || state='a merge is in progress'
            [ ! -f "$dir/CHERRY_PICK_HEAD" ] || state='a cherry-pick is in progress'
            [ ! -f "$dir/REVERT_HEAD" ] || state='a revert is in progress'
            if [ -f "$dir/BISECT_START" ]; then state='a bisect is in progress'; b=$(cat "$dir/BISECT_START"); fi
            [ ! -f "$dir/index.lock" ] || state='index.lock exists'
        fi
        [ "$locked" = no ] || state='the worktree is locked'
        printf '%s\037%s\037%s\n' "$b" "$state" "$path"
    done >"$tmp/checkouts"

# ----------------------------------------------------------------- ownership

g for-each-ref --format='%(refname)' refs/heads | sed 's|^refs/heads/||' >"$tmp/local"
is_local() { grep -Fqx -- "$1" "$tmp/local"; }
email=$(g config user.email)

# The reflog texts of a commit that git creates. A fast-forward keeps the commit
# of somebody else, and a branch can be called "(pick)".
creates='^[^ ]+ [^ ]+ [^ ]+ (commit( \((initial|amend|merge|cherry-pick)\))?: |cherry-pick: |revert: |rebase( \(continue\))? \((pick|reword|squash|fixup|edit|continue)\): |pull .* \((pick|reword|squash|fixup|edit|continue)\): |(merge|pull) .*: Merge made by the '"'"')'
log='%H %ct %gd %gs'
{
    while IFS=$US read -r _ _ path; do g -C "$path" reflog show --date=unix --format="$log" HEAD -- 2>/dev/null; done <"$tmp/checkouts"
    while IFS= read -r b; do g reflog show --date=unix --format="$log" "refs/heads/$b" -- 2>/dev/null; done <"$tmp/local"
} | grep -E "$creates" | grep -Eiv 'fast-forward$' |
    awk '{ t = $3; sub(/^.*@\{/, "", t); sub(/\}$/, "", t) } t == $2 { print $1 }' | sort -u >"$tmp/made"

# The heads of the pull requests that are not the user's own
awk -v user="$user" -v prs="$tmp/prs" 'FILENAME == prs { split($0, f, "\037"); if (user != "" && f[3] == user && f[4] != "true") mine[f[1]] = 1; next }
    $2 ~ /^refs\/pull\// { split($2, a, "/"); if (!(a[3] in mine)) print $1 " " a[3] }' "$tmp/prs" "$tmp/ls.$remote" | sort >"$tmp/heads"

# doubts <local branch or ''> <remote head or ''> <base> <head of the user's own open PR or ''>
# One line for each reason to ask. No line: it is the user's own work.
doubts() {
    [ ! -s "$tmp/stop" ] || { echo "see the reason above"; return; }
    b=$1 other=$2 own=$4
    set -- "refs/remotes/$remote/$3"
    if [ -z "$(base_problem "$default")" ]; then set -- "$@" "refs/remotes/$remote/$default"; fi
    if [ -n "$own" ]; then
        g log --format='%H %an %ae %cn %ce' "$own" --not "$@" | grep -F '[bot]' | sed 's/ .*//; s/.*/commit & in the pull request is from a bot/'
        set -- "$@" "$own"
    fi
    : >"$tmp/tips"
    if [ -n "$b" ]; then
        id "refs/heads/$b" >"$tmp/tips"
        # From the oldest entry on: only a commit or a rebase may bring commits
        # that were not on the branch before
        g reflog show --date=unix --format="$log" "refs/heads/$b" -- 2>/dev/null | sed '1!G;h;$!d' >"$tmp/log"
        [ -s "$tmp/log" ] || [ -z "$(g rev-list -n 1 "refs/heads/$b" --not "$@")" ] || echo "the branch has no reflog, so nothing shows who made its commits"
        : >"$tmp/before"
        while read -r c line; do
            printf '%s\n' "$c" >>"$tmp/tips"
            if ! printf '%s %s\n' "$c" "$line" | grep -E "$creates" | grep -Eiqv 'fast-forward$'; then
                case $line in
                    *" rebase "*"(finish): "* | *" pull "*" (finish): "*) ;;
                    *) [ -z "$({ echo "$c"; sed 's/^/^/' "$tmp/before"; } | g rev-list --stdin -n 1 --not "$@")" ] ||
                        if [ -s "$tmp/before" ]; then echo "the branch was moved to $c, which was not on it"
                        else echo "the branch started at $c, which is not on the base"; fi ;;
                esac
            fi
            printf '%s\n' "$c" >>"$tmp/before"
        done <"$tmp/log"
        r=$(g config "branch.$b.remote"); m=$(g config "branch.$b.merge")
        case $m in refs/pull/*) echo "the branch follows $m" ;; esac
        [ -z "$r" ] || [ "$r" = . ] || is_remote "$r" || echo "the branch follows $r, which is not one of the remotes"
    fi
    if [ -n "$other" ]; then
        if has "$other"; then echo "$other" >>"$tmp/tips"; else echo "the remote's commit $other is not in this clone"; fi
    fi
    # Everything that the branch has, or ever had, was made here
    sort -u "$tmp/tips" | g rev-list --stdin --not "$@" | sort -u >"$tmp/all" || echo "git cannot list the commits"
    comm -23 "$tmp/all" "$tmp/made" >"$tmp/foreign"
    head -n 20 "$tmp/foreign" | sed 's/.*/commit & was not made in this clone/'
    [ "$(grep -c . "$tmp/foreign")" -le 20 ] || echo "$(grep -c . "$tmp/foreign") commits in all were not made in this clone"
    join "$tmp/heads" "$tmp/all" | sed 's/\(.*\) \(.*\)/commit \1 is the head of pull request \2, which is not the user'"'"'s/'
    # Another author or committer in what the branch has now
    for t in ${b:+"refs/heads/$b"} ${other:+"$other"}; do
        ! has "$t" || g log --format='%H%x1f%ae%x1f%ce' "$t" --not "$@"
    done | sort -u | while IFS=$US read -r c a k; do
        for e in "$a" "$k"; do
            case $e in "$email" | "$user@users.noreply.github.com" | *"+$user@users.noreply.github.com") ;;
                *) echo "commit $c has another author or committer"; break ;; esac
        done
    done
}

# What agreeing cannot settle: the work is, or follows, somebody else's pull request
others='^(the branch follows |commit [0-9a-f]+ is the head of pull request )'

# reasons <yes|no>: print the reasons in $tmp/doubts, and what to do about them.
# "yes" when the branch is as somebody pushed it to the user's own repository or
# to the base repository, so that naming it is enough.
reasons() {
    lines reason <"$tmp/doubts"
    if grep -Eq "$others" "$tmp/doubts"; then say "  next: offer-review"
    elif [ "$1" = yes ]; then say "  next: ask-unless-named"
    else say "  next: ask"; fi
}
settle() { # after the user agreed, only what that cannot settle is left
    [ "$agreed" = no ] || [ "$1" = no ] || { grep -E "$others" "$tmp/doubts" >"$tmp/left"; mv "$tmp/left" "$tmp/doubts"; }
}

# ---------------------------------------------------------------- candidates

# found <level> <value> <branch or PR>: the lowest level decides the result
found() { printf '%s\037%s\037%s\n' "$1" "$2" "$3" >>"$tmp/found"; }

checkout_of() { # prints where a branch is checked out, and sets where and state
    where=none state=ready path=''
    line=$(awk -F '\037' -v b="$1" 'b != "" && $1 == b' "$tmp/checkouts" | head -n 1)
    if [ -z "$line" ]; then say "  checkout: none"; else
        line=${line#*"$US"}; state=${line%%"$US"*}; path=${line#*"$US"}
        say "  checkout: $path"
        where=elsewhere
        case ${path#"$main_checkout"} in
            /.devflow/worktrees/review-pr-*) state='this is a review worktree, which never holds the work of the user' ;;
            /.devflow/worktrees/* | /.claude/worktrees/*) where=own ;;
        esac
        case $state in ready | squash) ;; *) say "  reason: $state" ;; esac
    fi
    [ -z "$1" ] || g reflog show --format='%gd %gs' refs/stash -- 2>/dev/null | while read -r s text; do
        case $text in "WIP on $1: "* | "On $1: "*) say "  stash: $s" ;; esac
    done
}

# decide <level> <local branch or ''> <commit on the remote or ''> <label>: only for the user's own work
decide() {
    level=$1 b=$2 other=$3 label=$4 ahead=0 behind=0 dirty=0
    checkout_of "$b"
    if [ -n "$b" ] && [ -n "$other" ]; then
        ahead=$(g rev-list --count "refs/heads/$b" --not "$other"); behind=$(g rev-list --count "$other" --not "refs/heads/$b")
        say "  ahead: $ahead"; say "  behind: $behind"
    fi
    case $state in ready | squash) ;; *) found "$level" busy "$label"; return ;; esac
    if [ -n "$path" ]; then
        g -C "$path" status --porcelain --untracked-files=normal >"$tmp/changes" || { say "  reason: git status fails"; found "$level" unknown "$label"; return; }
        dirty=$(grep -c . "$tmp/changes")
        [ "$dirty" -eq 0 ] || say "  changes: $dirty"
        head -n 40 "$tmp/changes" | lines change
        [ "$dirty" -le 40 ] || say "  changes: only the first 40 are listed"
    fi
    if [ "$ahead" -gt 0 ] && [ "$behind" -gt 0 ]; then found "$level" diverged "$label"
    elif [ "$state" = squash ]; then say "  reason: a squashed merge is waiting for its commit"; found "$level" ask-changes "$label"
    elif [ "$dirty" -eq 0 ]; then found "$level" continue "$label"
    elif [ "$where" = own ]; then found "$level" continue-with-changes "$label"
    else found "$level" ask-changes "$label"; fi
}

local_of() { # the local branch for branch $2 of remote $1
    g for-each-ref --format='%(upstream:remotename)%1f%(upstream:remoteref)%1f%(refname)' refs/heads |
        awk -F '\037' -v r="$1" -v m="refs/heads/$2" '$1 == r && $2 == m { print substr($3, 12); f = 1; exit } END { exit !f }' && return
    [ "$2" = "$default" ] || [ "$2" = "$base" ] || ! is_local "$2" || printf '%s\n' "$2"
}

pr_candidate() {
    hr='' lb='' named=no
    [ "$head" = unknown ] || hr=$(remote_of "$head")
    [ -z "$hr" ] || lb=$(local_of "$hr" "$name")
    [ "$num" != "$pr" ] || named=yes
    [ -z "$branch" ] || { [ "$lb" != "$branch" ] && [ "$name" != "$branch" ]; } || named=yes
    # Their branches are not looked at again on their own
    [ -z "$lb" ] || printf '%s\n' "$lb" >>"$tmp/seen"
    [ "$head" != "$repo" ] || printf '%s\n' "$name" >>"$tmp/seen"

    kind=unknown-pr level=5 value=review-only
    if [ "$state" = MERGED ]; then kind=merged-pr level=6 value=merged
    elif [ "$bot" = true ]; then kind='bot-pr'
    elif [ "$bot" != false ] && [ "$author" != "$user" ]; then :
    elif [ "$state" = CLOSED ]; then
        if [ "$author" = "$user" ] || [ "$cross" = false ]; then kind=closed-pr level=7 value=closed; else kind=stranger-pr; fi
    elif [ "$author" = "$user" ]; then kind=own-pr level=1
    elif [ "$cross" = false ]; then
        kind=teammate-pr level=4 value=ask-teammate
        [ "$agreed$named" != yesyes ] || value=''
    elif [ "$cross" = true ]; then kind=stranger-pr; fi

    say "candidate: $kind"
    say "  pr: $num $state fork=$cross bot=$bot author=$author"
    say "  pr-base: $pbase"
    say "  pr-head: $oid"
    say "  pr-branch: $head $name"
    [ "$link" = no ] || say "  link: $link issue $issue"
    [ -z "$lb" ] || say "  local: $(id "refs/heads/$lb") $lb"
    case $kind in
        own-pr) own_pr; return ;;
        teammate-pr) [ -n "$value" ] || { own_pr; return; } ;;
        merged-pr)
            if [ -n "$lb" ] && has "$oid"; then g rev-list -n 20 "refs/heads/$lb" --not "$oid" "refs/remotes/$remote/$base" | lines beyond
            elif [ -n "$lb" ]; then say "  reason: the merged commit is not in this clone, so what lies beyond it is not known"; fi
            [ -z "$lb" ] || checkout_of "$lb" ;;
    esac
    # Somebody else's pull request from a fork, or a bot's, does not get in the way of the user's own work
    [ "$value" = review-only ] && [ "$named" = no ] || found "$level" "$value" "$num"
}

own_pr() {
    if [ "$head" != "$repo" ] && [ "${head%%/*}" != "$(lower "$user")" ]; then
        say "  reason: $head is neither the base repository nor a fork of the user"; say "  next: offer-review"; found 1 ask-owner "$num"; return
    fi
    problem=''
    if [ -z "$hr" ]; then problem="no remote points at $head"
    else
        [ -f "$tmp/ls.$hr" ] || fetch "$hr"
        problem=$(base_problem "$pbase" | head -n 1)
        if [ "$fetched" != ok ]; then problem="fetch: $fetched"
        elif [ "$(remote_head "$hr" "$name")" != "$oid" ] || ! has "$oid"; then problem="$hr does not have the pull request's commit on $name: it may have just moved"; fi
    fi
    if [ -n "$problem" ]; then say "  reason: $problem"; found 1 unknown "$num"; return; fi
    if [ "$head" = "$repo" ] && { [ "$name" = "$default" ] || [ "$name" = "$pbase" ]; }; then
        say "  reason: its branch is the default or the base branch of the base repository"; say "  next: ask"; found 1 ask-owner "$num"; return
    fi
    doubts "$lb" '' "$pbase" "$oid" >"$tmp/doubts"
    settle "$named"
    if [ -s "$tmp/doubts" ]; then reasons no; checkout_of "$lb"; found 1 ask-owner "$num"; return; fi
    others=$(g log --format=%ae "$oid" --not "refs/remotes/$remote/$pbase" | grep -Fvxc -- "$email")
    [ "$others" -eq 0 ] || say "  note: $others commits in the pull request have another author's email"
    say "  push: $hr HEAD:refs/heads/$name"
    decide 1 "$lb" "$oid" "$num"
}

branch_candidate() { # a branch that is not the head of a pull request above
    lb='' rh='' rr=''
    ! is_local "$1" || lb=$1
    for r in $remotes; do
        [ -n "$rh" ] || { rh=$(remote_head "$r" "$1"); rr=$r; }
    done
    [ -n "$lb$rh" ] || return 0
    if [ -n "$lb" ]; then
        doubts "$1" "$rh" "$base" '' >"$tmp/doubts"
    else echo "the branch is only on $rr, so nothing shows who made its commits" >"$tmp/doubts"; fi
    pushed=no
    case $(slug "$rr") in "$repo" | "$(lower "$user")"/*)
        [ -z "$rh" ] || { [ -n "$lb" ] && [ "$(id "refs/heads/$1")" != "$rh" ]; } || pushed=yes ;; esac
    if [ "$1" = "$branch" ]; then settle yes; else settle no; fi
    [ "$read_prs" = yes ] || echo "gh cannot answer, so an open pull request may exist" >>"$tmp/doubts"
    if [ -s "$tmp/doubts" ]; then say "candidate: unproven-branch"; else say "candidate: own-branch"; fi
    [ -z "$lb" ] || say "  local: $(id "refs/heads/$1") $1"
    [ -z "$rh" ] || say "  remote: $rh $rr/$1"
    if [ -s "$tmp/doubts" ]; then
        reasons "$pushed"; checkout_of "$lb"
        if [ "$read_prs" = yes ]; then found 3 ask-owner "$1"; else found 3 unknown "$1"; fi
    elif [ -n "$lb" ] && [ -z "$(g rev-list -n 1 "refs/heads/$1" --not "refs/remotes/$remote/$base")" ] && grep -Fqx "$(id "refs/heads/$1")" "$tmp/made"; then
        say "  reason: every commit is already on $remote/$base"; checkout_of "$1"; found 6 merged "$1"
    else decide 2 "$lb" "$rh" "$1"; fi
}

for r in $remotes; do slug "$r"; done >"$tmp/slugs"
awk -v pr="$pr" -v issue="$issue" -v branch="$branch" -v slugs="$tmp/slugs" 'BEGIN { FS = "\037" } FILENAME == slugs { ours[$0] = 1; next }
    $1 == pr || (issue != "" && $10 != "no") || (branch != "" && $7 == branch && ($6 in ours))' "$tmp/slugs" "$tmp/prs" >"$tmp/list"
if [ -n "$branch" ] && is_local "$branch"; then # a local branch can have another name than the pull request's
    g for-each-ref --format='%(upstream:remotename)%1f%(upstream:remoteref)' "refs/heads/$branch" | {
        IFS=$US read -r r m
        [ -z "$r" ] || awk -F '\037' -v h="$(slug "$r")" -v m="${m#refs/heads/}" '$6 == h && $7 == m' "$tmp/prs" >>"$tmp/list"
    }
fi
awk '!s[$0]++' "$tmp/list" >"$tmp/list.once"
while IFS=$US read -r num state author bot cross head name oid pbase link; do pr_candidate; done <"$tmp/list.once"

[ -z "$branch" ] || printf '%s\n' "$branch" >"$tmp/names"
if [ -n "$issue" ]; then
    { cat "$tmp/local"; for r in $remotes; do awk '$2 ~ /^refs\/heads\// { print substr($2, 12) }' "$tmp/ls.$r"; done; } |
        grep -Fvx -e "$default" -e "$base" | awk '!s[$0]++' >"$tmp/branches"
    grep -Ei -- "$strong" "$tmp/branches" >>"$tmp/names"
    # node-12 or release-12: the number is there, but it does not look like an issue
    grep -Eiv -- "$strong" "$tmp/branches" | grep -E "(^|[^0-9])$issue([^0-9]|\$)" | head -n 10 | lines name-only | sed 's/^  //'
fi
awk '!s[$0]++' "$tmp/names" >"$tmp/names.once"
while IFS= read -r one; do grep -Fqx -- "$one" "$tmp/seen" || branch_candidate "$one"; done <"$tmp/names.once"

# -------------------------------------------------------------------- result

top=$(sort -n "$tmp/found" | head -n 1)
level=${top%%"$US"*} rest=${top#*"$US"}
if [ -s "$tmp/stop" ]; then say "result: unknown"
elif [ -z "$top" ] && [ "$state_of_issue" = CLOSED ]; then say "result: closed $issue"
elif [ -z "$top" ]; then say "result: none"
elif [ "$level" -le 2 ] && [ "$(grep -c "^$level$US" "$tmp/found")" -gt 1 ]; then say "result: ask-which"
else say "result: ${rest%%"$US"*} ${rest#*"$US"}"; fi
