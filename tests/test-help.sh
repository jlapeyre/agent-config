#!/usr/bin/env bash
# Every bin/ script and hook: -h and --help print the same help (exit 0, starts with "usage:",
# states the exit status); an unknown option prints a short usage message to stderr only and
# exits 2 (hooks: 1, since 2 means "block" to Claude Code).
# shellcheck disable=SC2016  # $1 etc. in single quotes are for bash -c
# shellcheck source=lib.sh
. "$(dirname -- "$0")/lib.sh"
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
export TMPDIR=$d   # agt-run's log goes here
ok() { T_PASS=$((T_PASS + 1)); echo "ok   $1"; }
bad() { T_FAIL=$((T_FAIL + 1)); echo "FAIL $1"; }

for f in "$T_ROOT"/bin/* "$T_ROOT"/hooks/*; do
  n=${f##*/}
  case $f in */hooks/*) want=1 ;; *) want=2 ;; esac
  "$f" -h </dev/null >"$d/h" 2>"$d/he"; rc=$?
  if [ $rc = 0 ] && [ ! -s "$d/he" ] && head -n 1 "$d/h" | grep -q "^usage: $n"; then ok "$n -h"
  else bad "$n -h (rc=$rc): $(head -c 200 "$d/h" "$d/he")"; fi
  "$f" --help </dev/null >"$d/l" 2>/dev/null; rc=$?
  if [ $rc = 0 ] && cmp -s "$d/h" "$d/l"; then ok "$n --help same as -h"; else bad "$n --help (rc=$rc)"; fi
  if grep -q '^Exit status' "$d/h"; then ok "$n help states exit status"; else bad "$n help lacks 'Exit status'"; fi
  "$f" --no-such-option </dev/null >"$d/o" 2>"$d/e"; rc=$?
  if [ $rc = "$want" ]; then ok "$n unknown option -> $want"; else bad "$n unknown option: rc=$rc want $want"; fi
  if [ ! -s "$d/o" ] && grep -q -- '--help' "$d/e" && [ "$(wc -l <"$d/e")" -le 6 ]; then
    ok "$n misuse: short, stderr only, points to --help"
  else bad "$n misuse output: stdout=$(head -c 100 "$d/o") stderr=$(head -c 300 "$d/e")"; fi
done

# bin/ scripts: misuse shows the synopsis (the help up to its first blank line)
for f in "$T_ROOT"/bin/*; do
  n=${f##*/}
  "$f" -h | sed '/^$/,$d' >"$d/syn"
  "$f" --no-such-option 2>"$d/e"
  if grep -qFf "$d/syn" "$d/e" && grep -q "^$n: unknown option --no-such-option" "$d/e"; then ok "$n misuse names the option, shows synopsis"
  else bad "$n misuse lacks synopsis or message: $(head -c 300 "$d/e")"; fi
done

check "agt with no args lists tools" 0 2 agt
expect "list has agt-fetch" "agt-fetch "
expect "list has agt-pwait" "agt-pwait "
expect "list has agt-doctor" "agt-doctor "
expect "list has agt-stamp" "agt-stamp "
check "agt -h lists tools and hooks" 0 2 agt -h
expect "help lists tools" "agt-git-state "
expect "help names hooks" "agt-guard-bash agt-log-web"
check "agt -V" 0 2 agt -V
expect "version" "agt $(cat "$T_ROOT/VERSION")"
check "agt TOOL --help dispatches" 0 2 agt pwait --help
expect "dispatched help" "usage: agt-pwait"
check "missing option argument -> 2" 2 2 agt-pwait -t
expect "names the option" "option -t needs an argument"
check "non-numeric timeout -> 2" 2 2 agt-until -t soon file /
expect "says what is wrong" "-t needs a whole number, not 'soon'"
# regression: 08 passed the check, then bash arithmetic failed on it as bad octal (exit 1)
check "leading zero refused (agt-until -t 08)" 2 2 agt-until -t 08 file /
expect "says why" "-t needs a whole number without leading zeros, not '08'"
check "leading zero refused (agt-run -n 08)" 2 2 agt-run -n 08 -- true
check "leading zero refused (agt-pwait -t 09)" 2 2 agt-pwait -t 09 -x zz_absent_name
check "leading zero refused (agt-kill -g 08)" 2 2 agt-kill -g 08 -f zz_absent_kill
check "zero is still a whole number" 0 2 agt-until -t 0 file /
check "-w 0 refused (needs at least 1)" 2 2 agt-run -w 0 -- true
expect "says at least 1" "-w needs a whole number of at least 1, not '0'"
check "agt-run --help after -- is the command's" 0 2 agt-run -- bash -c 'echo "got $1"' _ --help
expect "argument passed through" "got --help"
t_done
