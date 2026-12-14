#!/usr/bin/env bash
# Tests for agt-ws (init, status) and the agt-log-web hook.
# shellcheck disable=SC2016  # $1 etc. in single quotes are for bash -c
# shellcheck source=lib.sh
. "$(dirname -- "$0")/lib.sh"
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
H=$T_ROOT/hooks/agt-log-web

# init
check "init a new workspace" 0 2 agt-ws init "$d/ws"
expect "reports creation" "created sources/ notes/ work/, AGENTS.md and CLAUDE.md"
check "folders made" 0 1 test -d "$d/ws/sources" -a -d "$d/ws/notes" -a -d "$d/ws/work"
check "findings template" 0 1 grep -q '^# Findings' "$d/ws/notes/findings.md"
check "AGENTS.md has the rules" 0 1 grep -qxF '## Workspace rules (agt-ws)' "$d/ws/AGENTS.md"
check "CLAUDE.md ends with the import @AGENTS.md" 0 1 test "$(tail -n 1 "$d/ws/CLAUDE.md")" = "@AGENTS.md"
check "CLAUDE.md: a comment and the import only" 0 1 test "$(grep -cv '^<!--.*-->$' "$d/ws/CLAUDE.md")" = 1
check "work/ ignored" 0 1 grep -qx 'work/' "$d/ws/.gitignore"
check "empty sources/index.tsv (workspace marker)" 0 1 test -f "$d/ws/sources/index.tsv" -a ! -s "$d/ws/sources/index.tsv"
check "status: empty index counts 0 fetches" 0 3 agt-ws status "$d/ws"
expect "0 fetches, not -1" "sources indexed: 0 fetches"
echo "my note" >>"$d/ws/notes/findings.md"
check "init again" 0 2 agt-ws init "$d/ws"
expect "rules already there" "AGENTS.md already has the workspace rules"
expect "import already there" "CLAUDE.md already imports AGENTS.md"
check "one work/ line" 0 1 test "$(grep -cx 'work/' "$d/ws/.gitignore")" = 1
check "findings not overwritten" 0 1 grep -qx "my note" "$d/ws/notes/findings.md"
printf 'fetched\tfile\n' >"$d/ws/sources/index.tsv"
check "index.tsv not overwritten" 0 2 bash -c 'agt-ws init "$1" >/dev/null && grep -q fetched "$1/sources/index.tsv"' _ "$d/ws"
mkdir "$d/own"; echo "# mine" >"$d/own/AGENTS.md"; echo "# mine too" >"$d/own/CLAUDE.md"
check "init with own AGENTS.md and CLAUDE.md" 0 2 agt-ws init "$d/own"
expect "AGENTS.md not changed, rules printed" "AGENTS.md exists, so it was not changed. Add these rules"
expect "rules in output" "## Workspace rules (agt-ws)"
expect "CLAUDE.md not changed, import asked for" "add this line to it: @AGENTS.md"
check "own AGENTS.md untouched" 0 1 test "$(cat "$d/own/AGENTS.md")" = "# mine"
check "own CLAUDE.md untouched" 0 1 test "$(cat "$d/own/CLAUDE.md")" = "# mine too"
mkdir "$d/ownc"; echo "# mine" >"$d/ownc/CLAUDE.md"
check "init with own CLAUDE.md only" 0 2 agt-ws init "$d/ownc"
expect "AGENTS.md created" "created AGENTS.md"
expect "CLAUDE.md: import asked for" "add this line to it: @AGENTS.md"
check "AGENTS.md has the rules" 0 1 grep -qxF '## Workspace rules (agt-ws)' "$d/ownc/AGENTS.md"
check "own CLAUDE.md untouched" 0 1 test "$(cat "$d/ownc/CLAUDE.md")" = "# mine"
mkdir "$d/owna"; echo "# mine" >"$d/owna/AGENTS.md"
check "init with own AGENTS.md only" 0 2 agt-ws init "$d/owna"
expect "CLAUDE.md created" "created CLAUDE.md (imports AGENTS.md)"
check "CLAUDE.md imports AGENTS.md" 0 1 grep -qx '@AGENTS.md' "$d/owna/CLAUDE.md"
check "own AGENTS.md untouched" 0 1 test "$(cat "$d/owna/AGENTS.md")" = "# mine"
# a workspace from an older agt-ws has the rules in CLAUDE.md; one importing ./AGENTS.md is fine too
mkdir "$d/old"; printf '# old\n\n## Workspace rules (agt-ws)\n' >"$d/old/CLAUDE.md"
check "init: rules in an old CLAUDE.md" 0 2 agt-ws init "$d/old"
expect "old CLAUDE.md accepted" "CLAUDE.md already has the workspace rules"
mkdir "$d/imp"; printf '# notes\n@./AGENTS.md\n' >"$d/imp/CLAUDE.md"
check "init: CLAUDE.md imports ./AGENTS.md" 0 2 agt-ws init "$d/imp"
expect "./AGENTS.md import accepted" "CLAUDE.md already imports AGENTS.md"
(cd "$d/own" && rm -rf sources notes work .gitignore)
check "DIR defaults to ." 0 2 bash -c 'cd "$1" && agt-ws init >/dev/null && test -d sources' _ "$d/own"
# regression: with no final newline in .gitignore, work/ was glued to the last line (buildwork/)
mkdir "$d/gi1"; printf 'build' >"$d/gi1/.gitignore"
check "init: .gitignore without final newline" 0 2 agt-ws init "$d/gi1"
check "last line kept, work/ on its own line" 0 1 test "$(cat "$d/gi1/.gitignore")" = $'build\nwork/'
mkdir "$d/gi2"; printf 'build\n/work\n' >"$d/gi2/.gitignore"
check "init: work already ignored as /work" 0 2 agt-ws init "$d/gi2"
check "no second work entry" 0 1 test "$(cat "$d/gi2/.gitignore")" = $'build\n/work'

# status: sources mentioned by stem (in notes/) or by URL (in a top-level report) count as used
printf -- '---\nurl: "https://example.org/alpha"\n---\ntext\n' >"$d/ws/sources/alpha.md"
printf -- '---\nurl: "https://example.org/beta"\n---\ntext\n' >"$d/ws/sources/beta.md"
printf -- '---\nurl: "https://example.org/gamma"\n---\ntext\n' >"$d/ws/sources/gamma.md"
echo "claim, see alpha" >>"$d/ws/notes/findings.md"
echo "As https://example.org/beta says" >"$d/ws/report.md"
echo "gamma" | tee -a "$d/ws/AGENTS.md" >>"$d/ws/CLAUDE.md"   # not reports: gamma stays unused
check "status" 0 3 agt-ws status "$d/ws"
expect "folder sizes" "sources/"
expect "disk line" "% used"
expect "unused count" "sources not mentioned in notes/ or the report: 1 of 3"
expect "unused listed" "  gamma"
case $T_OUT in *"  alpha"* | *"  beta"*) T_FAIL=$((T_FAIL + 1)); echo "FAIL used source listed as unused";;
  *) T_PASS=$((T_PASS + 1)); echo "ok   used sources not listed";; esac
# regression: plain substring match counted foo as used when notes cited foo-2, page when they
# said "pages", and a URL when a longer one started with it
agt-ws init "$d/bw" >/dev/null
src() { printf -- '---\nurl: "%s"\n---\ntext\n' "$2" >"$d/bw/sources/$1.md"; }
src foo https://example.org/foo; src foo-2 https://example.org/foo2; src page https://example.com/
src delta https://example.org/delta; src eps https://example.org/eps/; src zeta https://example.org/z
printf 'see foo-2 for the numbers\ntwo pages say so\nsee sources/zeta.md\n' >>"$d/bw/notes/findings.md"
echo "Compare https://example.org/delta-2 and (https://example.org/eps)." >"$d/bw/report.md"
check "status: whole-word matches" 0 3 agt-ws status "$d/bw"
expect "unused count" "sources not mentioned in notes/ or the report: 3 of 6"
for b in foo page delta; do expect "$b unused" "$(printf '\n  %s\n' "$b")"; done
case $T_OUT in *$'\n  foo-2'* | *$'\n  eps'* | *$'\n  zeta'*) T_FAIL=$((T_FAIL + 1)); echo "FAIL cited source listed as unused";;
  *) T_PASS=$((T_PASS + 1)); echo "ok   foo-2, eps (URL with / and .), zeta (sources/zeta.md) used";; esac
agt-ws init "$d/empty" >/dev/null
check "status: no sources" 0 3 agt-ws status "$d/empty"
expect "0 of 0" "sources not mentioned in notes/ or the report: 0 of 0"
check "status warns over AGT_WS_WARN_MB" 0 3 env AGT_WS_WARN_MB=-1 agt-ws status "$d/ws"
expect "size warning" "WARNING: workspace is over -1 MB"
check "status: not a workspace -> 1" 1 2 agt-ws status "$d/own/work"
check "status: missing dir -> 1" 1 2 agt-ws status "$d/nope"

# usage errors
check "no command -> 2" 2 1 agt-ws
check "unknown command -> 2" 2 1 agt-ws clean
check "too many args -> 2" 2 1 agt-ws init a b
check "option as DIR -> 2" 2 1 agt-ws status -x

# agt-log-web: logs to sources/fetch-log.jsonl in $CLAUDE_PROJECT_DIR, else the event's cwd
ev='{"session_id":"s1","cwd":"%s","tool_name":"WebFetch","tool_input":{"url":"https://example.org"},"tool_response":"summary"}'
log=$d/ws/sources/fetch-log.jsonl
# shellcheck disable=SC2059
printf "$ev" /nonexistent | CLAUDE_PROJECT_DIR=$d/ws "$H"
check "hook exit 0" 0 1 test $? = 0
check "hook logged one line" 0 1 test "$(wc -l <"$log")" = 1
check "log line is JSON with the tool" 0 1 python3 -c 'import json,sys; r=json.loads(open(sys.argv[1]).readline()); assert r["tool"]=="WebFetch" and r["session"]=="s1" and r["input"]["url"]=="https://example.org"' "$log"
# shellcheck disable=SC2059
printf "$ev" "$d/ws" | env -u CLAUDE_PROJECT_DIR "$H"
check "hook falls back to the event cwd" 0 1 test "$(wc -l <"$log")" = 2
check "hook: no sources/ -> nothing, exit 0" 0 2 bash -c 'printf "$1" "$2" | CLAUDE_PROJECT_DIR=$2 "$3"; test ! -e "$2/sources"' _ "$ev" "$d/own/work" "$H"
check "hook: bad JSON -> exit 0" 0 2 bash -c 'echo "not json" | CLAUDE_PROJECT_DIR=$1 "$2"' _ "$d/ws" "$H"
check "hook: bad JSON logs nothing" 0 1 test "$(wc -l <"$log")" = 2
# regression: any sources/ directory (common in code repos) was taken for a workspace, and
# every tool call was logged when the hook was registered without a matcher
mkdir -p "$d/repo/sources"
check "hook: sources/ without index.tsv -> nothing" 0 2 bash -c 'printf "$1" "$2" | CLAUDE_PROJECT_DIR=$2 "$3"; test ! -e "$2/sources/fetch-log.jsonl"' _ "$ev" "$d/repo" "$H"
bash_ev='{"session_id":"s1","cwd":"%s","tool_name":"Bash","tool_input":{"command":"ls"},"tool_response":"x"}'
check "hook: other tool -> nothing, no stdout" 0 2 bash -c 'out=$(printf "$1" "$2" | CLAUDE_PROJECT_DIR=$2 "$3") && test -z "$out"' _ "$bash_ev" "$d/ws" "$H"
check "hook: other tool not logged" 0 1 test "$(wc -l <"$log")" = 2
check "hook: WebSearch logged, no stdout" 0 2 bash -c 'out=$(printf "$1" "$2" | sed s/WebFetch/WebSearch/ | CLAUDE_PROJECT_DIR=$2 "$3") && test -z "$out"' _ "$ev" "$d/ws" "$H"
check "hook: WebSearch line added" 0 1 test "$(wc -l <"$log")" = 3
check "hook: JSON array -> exit 0" 0 2 bash -c 'echo "[1]" | CLAUDE_PROJECT_DIR=$1 "$2"' _ "$d/ws" "$H"
t_done
