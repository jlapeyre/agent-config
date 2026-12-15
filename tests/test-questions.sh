#!/usr/bin/env bash
# Tests for agt-questions (add, list, lint), on throwaway repositories with fixture ledgers.
# shellcheck disable=SC2016  # $1 etc. in single quotes are for bash -c
# shellcheck source=lib.sh
. "$(dirname -- "$0")/lib.sh"
# Physical path: git prints those, and on macOS TMPDIR is under the /var -> /private/var link.
d=$(mktemp -d); trap 'chmod -R u+w "$d" 2>/dev/null; rm -rf "$d"' EXIT
d=$(cd "$d" && pwd -P) || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export AGT_TODAY=2026-12-15
mkrepo() { # NAME: a repository with one commit
  git init -q -b main "$d/$1" && echo a >"$d/$1/f" && git -C "$d/$1" add f && git -C "$d/$1" commit -qm init
}
has() { grep -qxF -- "$2" "$1"; }   # FILE LINE: FILE has the whole line LINE
q4() { agt-questions add -t "$1" -c 'f:1' -w 'bar 2' -o 'a) x; b) y' -d a "${@:2}"; }   # TITLE [ARGS]

# no ledger yet
mkrepo r
R=$d/r L=$d/r/private/questions.md
check "add without a ledger -> 1" 1 2 q4 T "$R"
expect "says to run agt-private init" "no ledger: $L. Run agt-private init in $R first."
check "list without a ledger" 0 2 agt-questions list "$R"
expect "names the repository" "no ledger: $R"
expect "zero totals" "total: 0 open, 0 blocking, in 0 ledgers"
check "lint without a ledger" 0 2 agt-questions lint "$R"
expect "names the repository" "no ledger: $R"

# a new ledger, as agt-private init makes it (its seeding is tested in test-private.sh);
# private/ is its own repository there
git init -q "$R/private" && mkdir "$R/private/briefs"
printf '<!-- agt-questions ledger v1 slug=r next=1 -->\n# Questions\n' >"$L"
check "new ledger passes lint" 0 2 agt-questions lint "$R"
expect "says ok" "ok: $L"

# add
check "add" 0 2 env AGT_TODAY=2026-12-01 agt-questions add -t 'First question' -c 'f:1, g:2' \
  -w 'bar 1: a name the owner types' -o 'a) x; b) y' -d a "$R"
check "prints the ID only" 0 1 test "$T_OUT" = r:Q1
check "next= incremented" 0 1 test "$(head -n 1 "$L")" = '<!-- agt-questions ledger v1 slug=r next=2 -->'
check "header written" 0 1 has "$L" '### r:Q1 [open] First question'
check "fields written, in order" 0 1 bash -c 'grep -A5 -xF "### r:Q1 [open] First question" "$1" | tail -n 5 | cmp -s - <(printf "%s\n" "at: 2026-12-01" "ctx: f:1, g:2" "why: bar 1: a name the owner types" "opts: a) x; b) y" "default: a")' _ "$L"
mkdir "$R/sub"
check "add -b from a subfolder, no DIR" 0 2 bash -c 'cd "$1/sub" && agt-questions add -b -t Blocker -c f:2 -w "bar 3" -o "a) pay" -d wait' _ "$R"
check "blocking ID" 0 1 test "$T_OUT" = r:Q2
check "blocking header" 0 1 has "$L" '### r:Q2 [open] [blocking] Blocker'
check "add from inside private/" 0 2 bash -c 'cd "$1/private/briefs" && agt-questions add -t Inner -c f:3 -w w -o "a) -h is text here" -d a' _ "$R"
check "written to the outer ledger" 0 1 has "$L" '### r:Q3 [open] Inner'
check "an option-like value is kept" 0 1 has "$L" 'opts: a) -h is text here'
check "no private/private" 0 1 test ! -e "$R/private/private"
git -C "$R" worktree add -q -b feat "$d/wt"
check "add from a linked worktree" 0 2 q4 'From the worktree' "$d/wt"
check "written to the main checkout's ledger" 0 1 has "$L" '### r:Q4 [open] From the worktree'
check "nothing in the worktree" 0 1 test ! -e "$d/wt/private"
check "ledger still passes lint" 0 2 agt-questions lint "$R"

# add: usage errors and refusals leave the ledger as it was
cp "$L" "$d/L.before"
check "add: missing -w -> 2" 2 1 agt-questions add -t T -c c -o o -d a "$R"
expect "names it" "add needs -w with a value"
check "add: blank -t -> 2" 2 1 agt-questions add -t '  ' -c c -w w -o o -d a "$R"
check "add: two lines -> 2" 2 1 agt-questions add -t T -c $'c\nd' -w w -o o -d a "$R"
expect "says one line" "the value of -c must be one line"
check "add: -d wait without -b -> 2" 2 1 agt-questions add -t T -c c -w w -o o -d wait "$R"
check "add: title starts with [ -> 2" 2 1 agt-questions add -t '[x] T' -c c -w w -o o -d a "$R"
check "add: two DIRs -> 2" 2 1 q4 T "$R" "$R"
check "add: unknown option -> 2" 2 1 agt-questions add -x
check "ledger unchanged" 0 1 cmp -s "$L" "$d/L.before"
mkrepo bad; mkdir "$d/bad/private"; echo '# no header line' >"$d/bad/private/questions.md"
check "add: bad line 1 -> 1" 1 2 q4 T "$d/bad"
expect "says so" "is not a ledger header"
if [ "$(id -u)" != 0 ]; then   # root writes anyway
  chmod a-w "$R/private"
  check "add: ledger folder not writable -> 1" 1 2 q4 T "$R"
  expect "says what to do in a worktree" "put the question under ## Open Questions in HANDOFF.md"
  chmod u+w "$R/private"
  check "ledger unchanged, no temp file left" 0 1 bash -c 'cmp -s "$1" "$2" && ! ls -A "$3" | grep -q "^\.questions\."' _ "$L" "$d/L.before" "$R/private"
fi

# list: a fixture ledger; ages from AGT_TODAY; closed entries do not count
mkrepo l
mkdir -p "$d/l/private"
LL=$d/l/private/questions.md
cat >"$LL" <<'EOF'
<!-- agt-questions ledger v1 slug=l next=9 -->
# Questions

### l:Q1 [answered] Old and closed
at: 2026-10-01
ctx: f:1
why: w
opts: a) x
default: a
answer: a (2026-10-02)

### l:Q2 [open] Older open
at: 2026-12-03
ctx: f:1
why: w
opts: a) x
default: a

### l:Q3 [open] [blocking] Newer blocking
at: 2026-12-10
ctx: f:1
why: w
opts: a) x
default: wait
EOF
check "list one ledger" 0 2 agt-questions list "$d/l"
expect "header" "open  blk oldest  ledger"
expect "counts and age" "   2    1    12d  $LL"
expect "totals" "total: 2 open, 1 blocking, in 1 ledger"
mkrepo nolist
check "list: three repositories, two given twice, one without a ledger" 0 2 \
  agt-questions list "$d/l" "$R" "$d/l/private" "$d/wt" "$d/bad" "$d/nolist"
check "each ledger once" 0 1 test "$(grep -c '/private/questions.md$' <<<"$T_OUT")" = 3
check "list: a repository without a ledger" 0 2 agt-questions list "$d/l" "$d/nolist"
expect "no ledger line" "no ledger: $d/nolist (agt-private init there creates one)"
check "list is the default command" 0 2 bash -c 'cd "$1" && agt-questions' _ "$d/l"
expect "same line" "   2    1    12d  $LL"
check "list: no open entries" 0 2 agt-questions list "$d/bad"
expect "zero and a dash" "   0    0      -  $d/bad/private/questions.md"
mkdir "$d/plain"
check "list: not a repository -> 1" 1 2 agt-questions list "$d/plain"
expect "says so" "not inside a git work tree: $d/plain"
check "list: missing directory -> 1" 1 2 agt-questions list "$d/nope"
check "list: bad AGT_TODAY -> 1" 1 2 env AGT_TODAY=15-12-2026 agt-questions list "$d/l"
# ages over month ends and leap days
age() { printf '<!-- agt-questions ledger v1 slug=l next=9 -->\n### l:Q1 [open] T\nat: %s\n' "$1" >"$LL"
  AGT_TODAY=$2 agt-questions list "$d/l" | sed -n 2p | awk '{print $3}'; }
check "age across a year end" 0 1 test "$(age 2025-12-31 2026-01-02)" = 2d
check "age over Feb 28, common year" 0 1 test "$(age 2026-02-28 2026-03-01)" = 1d
check "age over Feb 28, leap year" 0 1 test "$(age 2024-02-28 2024-03-01)" = 2d
check "age over Feb 28, 2100 (not leap)" 0 1 test "$(age 2100-02-28 2100-03-01)" = 1d

# lint: one fixture per rule; each must exit 1 and point at FILE:LINE
mkrepo k
mkdir -p "$d/k/private/archive"
K=$d/k/private/questions.md A=$d/k/private/archive/questions-closed.md
H='<!-- agt-questions ledger v1 slug=k next=5 -->'
ent() { # ID STATUS [blocking] TITLE, then the five fields (the default from $DF, else a)
  printf '### %s\nat: 2026-12-01\nctx: f:1\nwhy: w\nopts: a) x; b) y\ndefault: %s\n' "$1" "${DF:-a}"; }
lint1() { # NAME EXPECTED: stdin is the ledger; lint must exit 1 and print EXPECTED
  cat >"$K"; check "lint: $1 -> 1" 1 2 agt-questions lint "$d/k"; expect "lint: $1: location and message" "$2"; }

{ echo "$H"; echo '# Questions'; echo; ent 'k:Q1 [open] One'; echo; DF='wait' ent 'k:Q2 [open] [blocking] Two'
  echo '  a continuation line'; echo; ent 'k:Q3 [answered] Three'; echo 'answer: b, said the owner (2026-12-10)'
  echo; ent 'k:Q4 [decided] Four'; echo 'decided: 2026-12-12, a, below the bar'; } >"$K"
check "lint: a clean ledger -> 0" 0 2 agt-questions lint "$d/k"
expect "says ok" "ok: $K"
cp "$K" "$d/K.good"
sed '1s/ -->$/ vendors=any -->/' "$d/K.good" >"$K"
check "lint: an extra key=value on line 1 is accepted" 0 2 agt-questions lint "$d/k"
# Q1 moved to the archive: ledger and archive together are clean
{ echo "$H"; echo; DF='wait' ent 'k:Q2 [open] [blocking] Two'; echo; ent 'k:Q3 [answered] Three'
  echo 'answer: b (2026-12-10)'; } >"$d/K.moved"
cp "$d/K.moved" "$K"
{ echo '# Closed questions'; echo; ent 'k:Q1 [decided] One'; echo 'decided: 2026-12-02, a, below the bar'; } >"$A"
check "lint: ledger and archive, clean -> 0" 0 2 agt-questions lint "$d/k"
expect "both files checked" "ok: $K $A"
rm "$A"

{ echo '<!-- ledger -->'; ent 'k:Q1 [open] T'; } | lint1 "bad line 1" "$K:1: line 1 is not <!-- agt-questions ledger v1"
{ echo '<!-- agt-questions ledger v1 next=5 -->'; ent 'k:Q1 [open] T'; } | lint1 "no slug" "$K:1: line 1: slug=SLUG missing"
{ echo '<!-- agt-questions ledger v1 slug=k next=05 -->'; ent 'k:Q1 [open] T'; } | lint1 "bad next" "$K:1: line 1: next=N missing"
: | lint1 "empty ledger" "$K:1: empty ledger"
{ echo "$H"; ent 'k:Q1 open T'; } | lint1 "malformed header" "$K:2: not a valid header"
{ echo "$H"; ent 'k:Q? [open] T'; } | lint1 "Q? in a ledger" "$K:2: unnumbered ID (Q?) in a ledger"
{ echo "$H"; ent 'k:Q1 [open] [blokking] T'; } | lint1 "title starts with [" "$K:2: the title starts with ["
{ echo "$H"; ent 'other:Q1 [open] T'; } | lint1 "another slug" "$K:2: slug other is not the slug on line 1 of the ledger, k"
{ echo "$H"; ent 'k:Q1 [open] T'; ent 'k:Q1 [open] U'; } | lint1 "repeated ID" "$K:8: ID k:Q1 is repeated (first at $K:2)"
{ echo "$H"; ent 'k:Q5 [open] T'; } | lint1 "ID not below next" "$K:2: ID k:Q5 is not below next=5"
{ echo "$H"; ent 'k:Q1 [open] T' | grep -v '^why:'; } | lint1 "missing field" "$K:2: missing field why:"
{ echo "$H"; ent 'k:Q1 [answered] T'; } | lint1 "answered without answer:" "$K:2: status answered needs the field answer:"
{ echo "$H"; ent 'k:Q1 [decided] T'; } | lint1 "decided without decided:" "$K:2: status decided needs the field decided:"
{ echo "$H"; ent 'k:Q1 [open] T'; echo 'answer: b'; } | lint1 "answer: in an open entry" "$K:2: answer: in an open entry"
{ echo "$H"; ent 'k:Q1 [decided] [blocking] T'; echo 'decided: 2026-12-02, a'; } | lint1 "blocking on a closed entry" "$K:2: [blocking] on a closed entry"
{ echo "$H"; DF='wait' ent 'k:Q1 [open] T'; } | lint1 "wait without blocking" "$K:2: default: wait without [blocking]"
{ echo "$H"; ent 'k:Q1 [open] T'; echo 'note: x'; } | lint1 "unknown field" "$K:8: unknown field note:"
{ echo "$H"; ent 'k:Q1 [open] T'; echo 'ctx: g:2'; } | lint1 "repeated field" "$K:8: repeated field ctx:"
{ echo "$H"; ent 'k:Q1 [open] T' | sed 's/^opts: .*/opts:/'; } | lint1 "empty field" "$K:6: empty field opts:"
{ echo "$H"; ent 'k:Q1 [open] T'; echo 'Yes, do b.'; } | lint1 "free text" "$K:8: text in an entry that is not a field"
{ echo "$H"; ent 'k:Q1 [open] T'; echo '## Answers'; } | lint1 "a heading in the entries" "$K:8: text in an entry that is not a field"
{ echo "$H"; echo '### k:Q1 [open] T'; echo '  indented'; } | lint1 "indented text before a field" "$K:3: indented text before any field"
{ echo "$H"; ent 'k:Q1 [open] T' | sed 's/^at: .*/at: 2026-13-01/'; } | lint1 "bad date" "$K:3: at: needs a date YYYY-MM-DD"
cp "$d/K.moved" "$K"
{ echo '# Closed'; ent 'k:Q3 [answered] Again'; echo 'answer: a (2026-12-02)'; } >"$A"
check "lint: ID in ledger and archive -> 1" 1 2 agt-questions lint "$d/k"
expect "points into the archive" "$A:2: ID k:Q3 is repeated (first at $K:"
{ echo '# Closed'; ent 'k:Q1 [open] Moved too soon'; } >"$A"
check "lint: open entry in the archive -> 1" 1 2 agt-questions lint "$d/k"
expect "says so" "$A:2: open entry in the archive"
check "lint: several repositories, one bad -> 1" 1 2 agt-questions lint "$R" "$d/k"
expect "the good one is ok" "ok: $L"

# usage errors
check "unknown option -> 2" 2 1 agt-questions -x
check "lint: unknown option -> 2" 2 1 agt-questions lint -x
t_done
