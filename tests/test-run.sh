#!/usr/bin/env bash
# Tests for agt-run.
. "$(dirname -- "$0")/lib.sh"
export TMPDIR; TMPDIR=$(mktemp -d); trap 'rm -rf "$TMPDIR"' EXIT

check "exit code kept (3)" 3 2 agt-run -- bash -c 'echo hi; exit 3'
expect "output shown" "hi"
expect "footer has rc" "rc=3"
check "timeout -> 124" 124 4 agt-run -t 1 -- sleep 10
# regression: a command that ignores TERM used to run on past -t; now KILL follows 10 s later
check "TERM ignored -> KILL after 10 s (137)" 137 14 agt-run -t 1 -- bash -c 'trap "" TERM; sleep 60'
check "caps lines" 0 2 agt-run -n 10 -- seq 1 1000
expect "omitted marker" "990 lines omitted"
expect "tail kept" "1000"
expect "head kept" "$(printf '1\n')"
check "truncates columns" 0 2 agt-run -w 20 -- bash -c 'printf "%0100d\n" 0'
case $T_OUT in *00000000000000000000000000*) echo "FAIL column cut"; T_FAIL=$((T_FAIL+1));; *) T_PASS=$((T_PASS+1)); echo "ok   columns cut";; esac
export MY_API_TOKEN=supersecretvalue123 PLAINVAR=visible
check "redacts NAME=value" 0 2 agt-run -- bash -c 'echo "GITHUB_TOKEN=abc123xyz"; echo ok'
case $T_OUT in *abc123xyz*) echo "FAIL leaked NAME=value"; T_FAIL=$((T_FAIL+1));; *) T_PASS=$((T_PASS+1)); echo "ok   NAME=value masked";; esac
# shellcheck disable=SC2016
check "redacts env value anywhere" 0 2 agt-run -- bash -c 'echo "leak: $MY_API_TOKEN end"; echo "$PLAINVAR"'
case $T_OUT in *supersecretvalue123*) echo "FAIL leaked env value"; T_FAIL=$((T_FAIL+1));; *) T_PASS=$((T_PASS+1)); echo "ok   env value masked";; esac
expect "non-secret kept" "visible"
check "env dump redacted" 0 2 agt-run -- env
case $T_OUT in *supersecretvalue123*) echo "FAIL env leak"; T_FAIL=$((T_FAIL+1));; *) T_PASS=$((T_PASS+1)); echo "ok   env dump masked";; esac
check "log file mode 0600 and redacted" 0 2 agt-run -- bash -c 'echo "API_KEY=zzz999"'
logf=$(printf '%s' "$T_OUT" | sed -n 's/.*log=\([^]]*\)].*/\1/p')
if [ -n "$logf" ] && [ "$(stat -c %a "$logf")" = 600 ] && ! grep -q zzz999 "$logf"; then T_PASS=$((T_PASS+1)); echo "ok   log 0600 redacted"; else T_FAIL=$((T_FAIL+1)); echo "FAIL log perms/redaction ($logf)"; fi
# regression: a secret value found inside the mask '***REDACTED***' made the masking loop endless
check "secret value inside the mask does not hang" 0 3 env ZZ_TOKEN=REDACTED timeout 5 agt-run -- echo 'a REDACTED b'
expect "value masked once" "a ***REDACTED*** b"
check "no command -> 2" 2 1 agt-run
t_done
