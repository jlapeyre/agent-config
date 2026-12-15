#!/usr/bin/env bash
# Tests for agt-kill.
. "$(dirname -- "$0")/lib.sh"
pids=(); trap 'kill -9 "${pids[@]}" 2>/dev/null' EXIT

# Tree: bash parent with a child sleep.
bash -c 'sleep 60 & wait' & tp=$!; pids+=("$tp")
sleep 0.5
child=$(pgrep -P "$tp"); pids+=("$child")
check "kill tree by PID" 0 4 agt-kill -g 2 "$tp"
expect "tree terminated" "terminated"
sleep 0.3
# Dead: ps lists no such PID, or its state is Z (exited, not yet reaped).
st=$(ps -o stat= -p "$child" 2>/dev/null); st=${st//[[:space:]]/}
if [ -n "$child" ] && { [ -z "$st" ] || [ "${st:0:1}" = Z ]; }; then
  T_PASS=$((T_PASS+1)); echo "ok   child died"; else T_FAIL=$((T_FAIL+1)); echo "FAIL child survived: pid '$child' stat '$st'"; fi
# kill -9 first: if agt-kill regresses, wait must not block for the job's lifetime.
kill -9 "$tp" 2>/dev/null; wait "$tp" 2>/dev/null

# TERM-ignoring process needs KILL.
bash -c 'trap "" TERM; while :; do sleep 1; done' & sp=$!; pids+=("$sp")
sleep 0.5
check "stubborn process is KILLed" 0 6 agt-kill -g 1 "$sp"
expect "reported killed" "killed"
kill -9 "$sp" 2>/dev/null; wait "$sp" 2>/dev/null

check "not running PID is ok" 0 1 agt-kill 999999
# Refuses own ancestor: the bash -c shell calling agt-kill.
check "refuses ancestor" 0 3 bash -c 'agt-kill $$; echo "still alive rc=$?"'
expect "ancestor rc is 1" "rc=1"
expect "ancestor message" "refusing"
# Pattern mode requires --yes.
( exec -a zz_kill_job sleep 30 ) & pids+=($!)
sleep 0.3
check "pattern without --yes does nothing -> 2" 2 2 agt-kill -f zz_kill_job
expect "lists match" "zz_kill_job"
check "job still alive" 0 1 agt-ps -f zz_kill_job
check "pattern with --yes kills; pattern in own cmdline not self-matched" 0 4 agt-kill -g 2 -f zz_kill_job --yes
sleep 0.3
check "job gone" 1 1 agt-ps -f zz_kill_job
check "no match -> 1" 1 1 agt-kill -f zz_absent_kill --yes
check "no args -> 2" 2 1 agt-kill
check "bad PID -> 1" 1 1 agt-kill abc
t_done
