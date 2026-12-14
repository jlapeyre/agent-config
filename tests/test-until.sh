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
( cd "$d" && exec python3 -m http.server "$port" --bind 127.0.0.1 >/dev/null 2>&1 ) & pids+=($!)
check "port opens" 0 6 agt-until -t 5 -i 1 port "$port"
check "http 200" 0 6 agt-until -t 5 -i 1 http "http://127.0.0.1:$port/"
check "http 404 -> 124" 124 5 agt-until -t 2 -i 1 http "http://127.0.0.1:$port/nope"
# regression: curl took [] and {} in the URL as glob patterns ("bad range") and never succeeded
check "http URL with [] and {}" 0 3 agt-until -t 2 -i 1 http "http://127.0.0.1:$port/?q=[1]{a}"

check "no args -> 2" 2 1 agt-until
check "bad kind -> 2" 2 1 agt-until bogus x
check "port missing arg -> 2" 2 1 agt-until port
t_done
