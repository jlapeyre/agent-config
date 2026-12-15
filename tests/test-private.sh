#!/usr/bin/env bash
# Tests for agt-private: init and the ledger it seeds (status and collect: not implemented yet).
# shellcheck disable=SC2016  # $1 etc. in single quotes are for bash -c
# shellcheck source=lib.sh
. "$(dirname -- "$0")/lib.sh"
# Physical path: git prints those, and on macOS TMPDIR is under the /var -> /private/var link.
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
d=$(cd "$d" && pwd -P) || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
mkrepo() { # NAME: a repository with one commit
  git init -q -b main "$d/$1" && echo a >"$d/$1/f" && git -C "$d/$1" add f && git -C "$d/$1" commit -qm init
}
ex() { echo "$d/$1/.git/info/exclude"; }
clean() { test -z "$(git -C "$d/$1" status --porcelain)"; }   # NAME: nothing to commit, nothing untracked

# a fresh repository
mkrepo r
check "init a fresh repo" 0 5 agt-private init "$d/r"
expect "reports set up" "agt-private: set up: $d/r/private"
expect "says how to commit" "git -C '$d/r/private' add -A"
P=$d/r/private
check "exclude has the three lines" 0 1 test "$(grep -cxE '/(private|HANDOFF\.md|ORCHESTRATOR_HANDOFF\.md)' "$(ex r)")" = 3
check "private/ is a git repository" 0 1 test -d "$P/.git"
check "private/ has no remote" 0 1 test -z "$(git -C "$P" remote)"
check "shared folders made" 0 1 bash -c 'for f in briefs agent-reports plainenglish sources cache archive; do test -d "$1/$f" || exit 1; done' _ "$P"
check "empty sources/index.tsv" 0 1 test -f "$P/sources/index.tsv" -a ! -s "$P/sources/index.tsv"
check "README.md seeded" 0 1 grep -q '^# private: r$' "$P/README.md"
check "AGENTS.md has the rules" 0 1 grep -qxF '## Private workspace rules (agt-private)' "$P/AGENTS.md"
check "AGENTS.md: never push, no remote" 0 1 grep -q 'Never push, and never add a remote unless the owner asks' "$P/AGENTS.md"
check ".gitignore: heavy data not tracked" 0 1 bash -c 'grep -qx "sources/repos/" "$1" && grep -qx "cache/\*" "$1"' _ "$P/.gitignore"
check "decisions.md seeded" 0 1 test -s "$P/decisions.md"
check "questions.md seeded: slug and next= on line 1" 0 1 test "$(head -n 1 "$P/questions.md")" = '<!-- agt-questions ledger v1 slug=r next=1 -->'
check "seeded ledger passes agt-questions lint" 0 2 agt-questions lint "$d/r"
check "AGENTS.md has the questions rules" 0 1 grep -qxF '## Questions for the owner (agt-questions)' "$P/AGENTS.md"
check "outer repo: nothing to commit, private/ not shown" 0 1 clean r
check "check-ignore names the exclude file for all three" 0 1 bash -c \
  'out=$(git -C "$1" check-ignore -v private HANDOFF.md ORCHESTRATOR_HANDOFF.md) && test "$(grep -c "^\.git/info/exclude:" <<<"$out")" = 3' _ "$d/r"
check "no commit made in private/" 1 1 git -C "$P" rev-parse -q --verify HEAD

# run again: nothing changes, nothing overwritten
echo "my note" >>"$P/README.md"
echo "my ledger note" >>"$P/questions.md"
cp "$(ex r)" "$d/ex.before"; (cd "$P" && find . -path ./.git -prune -o -print | sort) >"$d/files.before"
check "init again" 0 5 agt-private init "$d/r"
expect "already set up" "agt-private: already set up: $d/r/private"
check "exclude file unchanged" 0 1 cmp -s "$(ex r)" "$d/ex.before"
check "file list unchanged" 0 1 bash -c 'cd "$1" && find . -path ./.git -prune -o -print | sort | cmp -s - "$2"' _ "$P" "$d/files.before"
check "README.md not overwritten" 0 1 grep -qx "my note" "$P/README.md"
check "questions.md not overwritten" 0 1 grep -qx "my ledger note" "$P/questions.md"
# run from inside private/, whose own repository git finds first: refused, nothing nested
cp "$P/.git/info/exclude" "$d/pex.before"
check "init inside private/ -> 1" 1 5 bash -c 'cd "$1/briefs" && agt-private init' _ "$P"
expect "points to the outer repo" "Run agt-private init there"
check "no private/private" 0 1 test ! -e "$P/private"
check "private/'s exclude file unchanged" 0 1 cmp -s "$P/.git/info/exclude" "$d/pex.before"

# DIR defaults to .; from a subfolder, private/ goes at the top
mkrepo sub; mkdir "$d/sub/a"
check "init from a subfolder, no DIR" 0 5 bash -c 'cd "$1/a" && agt-private init' _ "$d/sub"
check "private/ at the top" 0 1 test -d "$d/sub/private/.git" -a ! -e "$d/sub/a/private"

# private/ with files but no .git: files kept; an AGENTS.md without the rules is not changed
mkrepo old; mkdir "$d/old/private"; echo "plan" >"$d/old/private/plan.md"; echo "# mine" >"$d/old/private/AGENTS.md"
check "init: private/ with files" 0 5 agt-private init "$d/old"
expect "rules printed for the own AGENTS.md" "AGENTS.md exists without the private workspace rules"
expect "rules in output" "## Private workspace rules (agt-private)"
expect "questions rules printed too" "AGENTS.md exists without the questions rules"
expect "questions rules in output" "## Questions for the owner (agt-questions)"
check "files kept" 0 1 test "$(cat "$d/old/private/plan.md")" = plan
check "own AGENTS.md untouched" 0 1 test "$(cat "$d/old/private/AGENTS.md")" = "# mine"
check "git init ran" 0 1 test -d "$d/old/private/.git"
check "outer repo clean" 0 1 clean old

# an AGENTS.md with the workspace rules but not the questions rules: only those are printed
mkrepo half; mkdir "$d/half/private"; printf '# mine\n\n## Private workspace rules (agt-private)\n' >"$d/half/private/AGENTS.md"
cp "$d/half/private/AGENTS.md" "$d/half.before"
check "init: AGENTS.md without the questions rules" 0 5 agt-private init "$d/half"
expect "questions rules printed" "AGENTS.md exists without the questions rules"
check "workspace rules not printed" 1 1 grep -q "without the private workspace rules" <<<"$T_OUT"
check "that AGENTS.md untouched" 0 1 cmp -s "$d/half/private/AGENTS.md" "$d/half.before"

# the slug is the folder name, with characters lint does not accept made -
mkrepo 'a b+c'
check "init: folder name with a space" 0 5 agt-private init "$d/a b+c"
check "slug a-b-c" 0 1 test "$(head -n 1 "$d/a b+c/private/questions.md")" = '<!-- agt-questions ledger v1 slug=a-b-c next=1 -->'
check "that ledger passes lint" 0 2 agt-questions lint "$d/a b+c"

# a tracked .gitignore with the names: warn, never edit it
mkrepo gi; printf 'private/\nHANDOFF.md\n' >"$d/gi/.gitignore"; git -C "$d/gi" add .gitignore; git -C "$d/gi" commit -qm gi
check "init: tracked .gitignore lists private/" 0 5 agt-private init "$d/gi"
expect "warns, names the file and line" "warning: .gitignore:1 (private/) is in a tracked file"
expect "warns for HANDOFF.md too" "warning: .gitignore:2 (HANDOFF.md)"
check ".gitignore unchanged, outer repo clean" 0 1 clean gi

# the exclude file: an unterminated last line; an existing entry in another form
mkrepo nl; printf '# mine' >"$(ex nl)"
check "init: exclude without final newline" 0 5 agt-private init "$d/nl"
check "last line kept, entries on their own lines" 0 1 test "$(head -n 2 "$(ex nl)")" = $'# mine\n/private'
mkrepo var; printf 'private/\nHANDOFF.md\n' >"$(ex var)"
check "init: entries already there as private/ and HANDOFF.md" 0 5 agt-private init "$d/var"
check "only the missing entry added" 0 1 test "$(cat "$(ex var)")" = $'private/\nHANDOFF.md\n/ORCHESTRATOR_HANDOFF.md'

# refusals: nothing is written
git -C "$d/r" worktree add -q -b feat "$d/wt"
cp "$(ex r)" "$d/ex.before"
check "linked worktree -> 1" 1 5 agt-private init "$d/wt"
expect "names the main checkout" "Run agt-private init in the main checkout, $d/r"
check "nothing made in the worktree" 0 1 test ! -e "$d/wt/private"
check "exclude file unchanged" 0 1 cmp -s "$(ex r)" "$d/ex.before"
git init -q -b main --separate-git-dir "$d/sep.git" "$d/sep"
check "separate git dir -> 1" 1 5 agt-private init "$d/sep"
expect "says why" "not $d/sep/.git"
mkrepo ln; mkdir "$d/elsewhere"; ln -s "$d/elsewhere" "$d/ln/private"
check "private is a symlink -> 1" 1 5 agt-private init "$d/ln"
check "symlink target untouched" 0 1 test -z "$(ls -A "$d/elsewhere")"
mkrepo file; echo x >"$d/file/private"
check "private is a file -> 1" 1 5 agt-private init "$d/file"
check "exclude not written" 1 1 grep -q private "$(ex file)"
mkrepo tr; mkdir "$d/tr/private"; echo x >"$d/tr/private/x"; git -C "$d/tr" add private; git -C "$d/tr" commit -qm p
check "tracked files under private/ -> 1" 1 5 agt-private init "$d/tr"
expect "says why" "git tracks files under"
check "no git init" 0 1 test ! -e "$d/tr/private/.git"
mkrepo neg; echo '!private' >"$d/neg/.gitignore"
check "a negating rule wins -> 1" 1 5 agt-private init "$d/neg"
expect "names the rule" "(.gitignore:1: !private)"
check "no git init" 0 1 test ! -e "$d/neg/private/.git"
check "not a repo -> 1" 1 2 agt-private init "$d/elsewhere"
check "missing dir -> 1" 1 2 agt-private init "$d/nope"

# an existing private repository with a remote: noted, kept
mkrepo rem; git init -q "$d/rem/private"; git -C "$d/rem/private" remote add origin "$d/nowhere.git"
check "init: private/ repo with a remote" 0 5 agt-private init "$d/rem"
expect "remote noted" "has remote(s): origin"
check "remote kept" 0 1 test "$(git -C "$d/rem/private" remote)" = origin

# tracked HANDOFF.md: warned about
mkrepo th; echo s >"$d/th/HANDOFF.md"; git -C "$d/th" add HANDOFF.md; git -C "$d/th" commit -qm h
check "init: tracked HANDOFF.md" 0 5 agt-private init "$d/th"
expect "warns" "warning: git tracks HANDOFF.md"

# not implemented yet; usage errors
check "status -> 1" 1 1 agt-private status
expect "not implemented" "status is not implemented yet"
check "collect -> 1" 1 1 agt-private collect
check "no command -> 2" 2 1 agt-private
check "unknown command -> 2" 2 1 agt-private clean
check "too many args -> 2" 2 1 agt-private init a b
check "option as DIR -> 2" 2 1 agt-private init -x
t_done
