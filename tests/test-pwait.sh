#!/usr/bin/env bash
# Tests for agt-pwait and agt-ps, including the pgrep -f self-match regression.
. "$(dirname -- "$0")/lib.sh"
pids=()
cleanup() { kill "${pids[@]}" 2>/dev/null; [ -z "${tmpd:-}" ] || rm -rf "$tmpd"; }
trap cleanup EXIT

# Bug reproduction: naive loop never ends (pattern is in its own parent's cmdline). Only where
# pgrep can match its own parent (procps); macOS pgrep skips all its ancestors, so the loop ends.
# In the probe pgrep must not be the last command, or bash execs it and no parent is left.
if [ "$(bash -c 'pgrep -f zz_anc_probe >/dev/null && echo y')" = y ]; then
  check "regression: naive pgrep -f loop self-matches (stuck until timeout)" 124 8 \
    timeout 3 bash -c 'while pgrep -f zz_absent_naive; do sleep 1; done'
elif [ -n "${AGT_TEST_REQUIRE_SELFMATCH:-}" ]; then # set in Linux CI: there the test must run
  T_FAIL=$((T_FAIL+1))
  echo "FAIL regression: naive pgrep -f loop: probe found no self-match, AGT_TEST_REQUIRE_SELFMATCH set"
else
  echo "skip regression: naive pgrep -f loop (this pgrep never matches its own ancestors)"
fi
# The fix: pattern in the calling bash -c cmdline, nothing real running.
check "pwait -f absent pattern returns 0 fast (pattern in parent cmdline)" 0 1 \
  bash -c 'agt-pwait -t 5 -f zz_absent_pw'
check "pwait -f absent pattern via timeout wrapper" 0 1 timeout 10 agt-pwait -t 5 -f zz_absent_pw2
check "pwait -x absent name" 0 1 agt-pwait -t 5 -x zz_absent_name

( exec -a zz_real_job sleep 3 ) & pids+=($!)
sleep 0.3
t0=$SECONDS
check "pwait -f waits for a real job (~3s)" 0 6 agt-pwait -t 10 -i 1 -f zz_real_job
el=$((SECONDS - t0)) # the job has ~2.7 s left; returning sooner means it was not seen
if [ "$el" -ge 2 ]; then T_PASS=$((T_PASS+1)); echo "ok   pwait -f waited ${el}s for the job"
else T_FAIL=$((T_FAIL+1)); echo "FAIL pwait -f returned after ${el}s, before the job ended"; fi
sleep 20 & p=$!; pids+=("$p")
check "pwait -p times out with 124" 124 4 agt-pwait -t 2 -i 1 -p $p
# A copy of bash named zz_xname (pgrep -x: Linux matches the file name, macOS the basename of
# argv[0]; both are zz_xname), blocked reading a FIFO it holds open itself, so it starts no
# child. Not a copy of sleep: on Ubuntu 26.04 sleep is the multi-call uutils coreutils, which
# refuses to run under another name.
tmpd=$(mktemp -d); cp "$(command -v bash)" "$tmpd/zz_xname"; mkfifo "$tmpd/fifo"
# shellcheck disable=SC2016  # $1 is for the bash -c script
"$tmpd/zz_xname" -c 'read -r -t 20 <>"$1"' _ "$tmpd/fifo" & pids+=($!)
sleep 0.3
check "pwait -x exact comm name times out" 124 4 agt-pwait -t 2 -i 1 -x zz_xname
check "ps -x exact comm name" 0 1 agt-ps -x zz_xname
check "pwait -x NAME (comm) does not match unrelated name" 0 1 agt-pwait -t 3 -x zz_exact_nomatch

# Zombie: child of a parent that never reaps it counts as gone.
bash -c 'sleep 0.2 & exec sleep 30' & zp=$!; pids+=("$zp")
sleep 1
# Found with ps, not pgrep: BSD pgrep never lists zombies.
zc=$(ps -A -o pid=,ppid=,stat= | awk -v p="$zp" '$2 == p && $3 ~ /^Z/ { print $1 }')
if [ -n "$zc" ]; then check "pwait -p zombie counts as gone" 0 2 agt-pwait -t 5 -p "$zc"
else check "zombie setup" 0 1 false; fi

# Other-user PID: init (pid 1) is root-owned and alive; must count alive (EPERM-proof).
check "pwait -p other-user PID counts alive" 124 4 agt-pwait -t 2 -i 1 -p 1

# Usage errors
check "pwait no args -> 2" 2 1 agt-pwait
check "ps no args -> 2" 2 1 agt-ps
# agt-ps
( exec -a zz_ps_job sleep 5 ) & pids+=($!)
sleep 0.3
check "ps -f finds job" 0 1 agt-ps -f zz_ps_job
expect "ps output has cmdline" "zz_ps_job"
check "ps -f absent -> 1 (no self-match)" 1 1 bash -c 'agt-ps -f zz_absent_ps'
check "ps -p own shell excluded -> 1" 1 1 bash -c 'agt-ps -p $$'
# Dispatcher
check "agt lists tools" 0 1 agt
expect "agt lists pwait" "agt-pwait"
check "agt pwait dispatch" 0 1 agt pwait -t 3 -x zz_absent_name
check "agt unknown tool -> 2" 2 1 agt nosuchtool
# fish
if command -v fish >/dev/null; then
  check "pwait from fish" 0 2 fish -c 'agt-pwait -t 5 -f zz_absent_fish'
fi
t_done
