#!/usr/bin/env bash
# Tests for agt-until.
. "$(dirname -- "$0")/lib.sh"
d=$(mktemp -d); pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$d"' EXIT

check "file already exists" 0 1 agt-until -t 3 file "$d"
( sleep 1; touch "$d/late" ) & 
check "file appears later" 0 4 agt-until -t 5 -i 1 file "$d/late"
check "file never appears -> 124" 124 4 agt-until -t 2 -i 1 file "$d/never"

check "cmd succeeds" 0 1 agt-until -t 3 cmd -- true
check "cmd never succeeds -> 124" 124 4 agt-until -t 2 -i 1 cmd -- false
( sleep 1; touch "$d/c" ) &
check "cmd with args" 0 4 agt-until -t 5 -i 1 cmd -- test -e "$d/c"

# log: old matching lines must be ignored; new ones must count.
echo "READY old" > "$d/log"
check "log ignores old lines -> 124" 124 4 agt-until -t 2 -i 1 log "$d/log" READY
( sleep 1; echo "READY new" >> "$d/log" ) &
check "log sees new line" 0 4 agt-until -t 5 -i 1 log "$d/log" READY
echo "x" > "$d/log2"; ( sleep 1; echo "booted ok" >> "$d/log2" ) &
check "log regex" 0 4 agt-until -t 5 -i 1 log "$d/log2" 'boot(ed|ing) ok'

port=$((20000 + RANDOM % 20000))
check "port closed -> 124" 124 4 agt-until -t 2 -i 1 port "$port"
# Bound, not listening: macOS drops the connect instead of refusing it; -t must still hold.
python3 -I -c 'import socket, sys, time
s = socket.socket(); s.bind(("127.0.0.1", int(sys.argv[1]))); time.sleep(8)' "$port" & bp=$!
pids+=("$bp"); sleep 0.5
check "port bound, not listening -> 124 within -t" 124 5 agt-until -t 2 -i 1 port "$port"
kill "$bp" 2>/dev/null; wait "$bp" 2>/dev/null
# Opens in 1 s, bind and listen back to back. (python3 -m http.server does a DNS lookup between
# the two, which took over 30 s on a macOS CI runner.)
python3 -I -c 'import socket, sys, time
time.sleep(1); s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", int(sys.argv[1]))); s.listen(); time.sleep(20)' "$((port + 1))" & pids+=($!)
check "port opens" 0 6 agt-until -t 5 -i 1 port "$((port + 1))"
port=$((port + 2))
( cd "$d" && exec python3 -m http.server "$port" --bind 127.0.0.1 >/dev/null 2>&1 ) & pids+=($!)
t0=$SECONDS # setup, not a check: http.server's start-up time is not agt-until's
if agt-until -t 90 -i 0.5 port "$port"; then echo "info http.server listening after $((SECONDS - t0))s"
else T_FAIL=$((T_FAIL + 1)); echo "FAIL http.server not listening after 90s"; fi
check "http 200" 0 6 agt-until -t 5 -i 1 http "http://127.0.0.1:$port/"
check "http 404 -> 124" 124 5 agt-until -t 2 -i 1 http "http://127.0.0.1:$port/nope"
# regression: curl took [] and {} in the URL as glob patterns ("bad range") and never succeeded
check "http URL with [] and {}" 0 3 agt-until -t 2 -i 1 http "http://127.0.0.1:$port/?q=[1]{a}"

check "no args -> 2" 2 1 agt-until
check "bad kind -> 2" 2 1 agt-until bogus x
check "port missing arg -> 2" 2 1 agt-until port
t_done
