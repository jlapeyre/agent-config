#!/usr/bin/env bash
# Tests for agt-git-state.
. "$(dirname -- "$0")/lib.sh"
# Physical path: git prints those, and on macOS TMPDIR is under the /var -> /private/var link.
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
d=$(cd "$d" && pwd -P) || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
# absent NAME SUBSTRING : $T_OUT from the last check must not contain SUBSTRING
absent() {
  case $T_OUT in
    *"$2"*) T_FAIL=$((T_FAIL + 1)); echo "FAIL $1: output has '$2': ${T_OUT:0:300}" ;;
    *) T_PASS=$((T_PASS + 1)); echo "ok   $1" ;;
  esac
}
cd "$d" || exit 1
git init -q -b main repo && cd repo || exit 1
echo a > f; git add f; git commit -qm init
mkdir private; echo hi > private/README.md
check "main checkout" 0 2 agt-git-state
expect "branch main" "branch:    main"
expect "main checkout noted" "this is the main checkout"
expect "private detected" "private:   $d/repo/private"
expect "private README named" "(read first: README.md)"
expect "private not ignored: warning" "WARNING:   $d/repo/private is not ignored by git"
echo rules > private/AGENTS.md
check "private/AGENTS.md" 0 2 agt-git-state
expect "private AGENTS.md named" "(read first: README.md AGENTS.md)"
echo rules > private/CLAUDE.md
check "private/CLAUDE.md also accepted" 0 2 agt-git-state
expect "private CLAUDE.md named" "(read first: README.md AGENTS.md CLAUDE.md)"
rm private/AGENTS.md private/CLAUDE.md
expect "clean" "staged=0 modified=0 untracked=1"
echo 'private/' > .gitignore; git add .gitignore; git commit -qm ignore
check "private/ ignored" 0 2 agt-git-state
absent "no warning when ignored" "WARNING"
echo b >> f; git add f; echo c >> f
check "dirty counts" 0 2 agt-git-state
expect "staged and modified" "staged=1 modified=1"
git checkout -q -- f; git reset -q --hard
git worktree add -q -b feat ../wt
cd ../wt || exit 1
check "worktree shows main checkout" 0 2 agt-git-state
expect "linked worktree" "LINKED WORKTREE"
expect "main path" "main:      $d/repo"
expect "feature branch" "branch:    feat"
# a "private/" line ignores the main checkout's directory, but not a symlink to it
ln -s ../repo/private private
check "worktree with a private symlink" 0 2 agt-git-state
expect "main's private/ still reported" "private:   $d/repo/private"
expect "symlink not ignored: warning" "WARNING:   $d/wt/private is not ignored by git"
absent "main's private/ is ignored: no warning for it" "WARNING:   $d/repo/private"
absent "a symlink is not listed as a worktree's own private/" "a worktree's"
echo /private >> "$d/repo/.git/info/exclude"
check "/private in info/exclude" 0 2 agt-git-state
absent "symlink ignored in the worktree too: no warning" "WARNING"
# an agent in a worktree writes the worktree's own private/; it is listed to be moved
rm private; mkdir -p private/topic; echo state > private/topic/HANDOFF.md
check "worktree with its own private/" 0 2 agt-git-state
expect "worktree's private/ listed" "private:   $d/wt/private  (a worktree's: move into $d/repo/private before removing it)"
absent "worktree's private/ ignored: no warning" "WARNING"
cd ../repo || exit 1
check "main checkout lists the worktree's private/" 0 2 agt-git-state
expect "listed from main" "private:   $d/wt/private  (a worktree's"
cd /tmp || exit 1
check "not a repo -> 1" 1 2 agt-git-state
t_done
