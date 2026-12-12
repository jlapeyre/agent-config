# shellcheck shell=bash
# Tiny test harness: source from a test-*.sh file. Counts pass/fail, prints failures.
T_ROOT=$(cd "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
export PATH="$T_ROOT/bin:$PATH"
T_PASS=0 T_FAIL=0
# check NAME EXPECTED_RC MAX_SECS CMD...   (runs CMD with bash -c; output in $T_OUT)
check() {
  local name=$1 want=$2 max=$3 t0 rc
  shift 3
  t0=$SECONDS
  T_OUT=$("$@" 2>&1); rc=$?
  if [ "$rc" = "$want" ] && [ $((SECONDS - t0)) -le "$max" ]; then
    T_PASS=$((T_PASS + 1)); echo "ok   $name"
  else
    T_FAIL=$((T_FAIL + 1)); echo "FAIL $name (rc=$rc want $want, $((SECONDS - t0))s, max ${max}s): ${T_OUT:0:200}"
  fi
}
# expect NAME SUBSTRING : $T_OUT from the last check must contain SUBSTRING
expect() {
  case $T_OUT in
    *"$2"*) T_PASS=$((T_PASS + 1)); echo "ok   $1" ;;
    *) T_FAIL=$((T_FAIL + 1)); echo "FAIL $1: output lacks '$2': ${T_OUT:0:200}" ;;
  esac
}
t_done() { echo "== $(basename "$0"): pass=$T_PASS fail=$T_FAIL"; [ "$T_FAIL" = 0 ]; }
