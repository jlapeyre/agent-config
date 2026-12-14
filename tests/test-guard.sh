#!/usr/bin/env bash
# Tests for hooks/agt-guard-bash: real PreToolUse stdin JSON shapes, deny vs allow.
# shellcheck disable=SC2016
# shellcheck source=lib.sh
. "$(dirname -- "$0")/lib.sh"
G=$T_ROOT/hooks/agt-guard-bash
command -v jq >/dev/null || { echo "skip: no jq"; exit 0; }

mk() { jq -cn --arg c "$1" '{session_id:"s",cwd:"/tmp",hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:$c,description:"d"}}'; }
run() { mk "$1" | "$G"; }   # prints guard stdout
deny() { check "deny: $1" 0 5 bash -c 'out=$(printf %s "$1" | "$2"); case $out in *\"permissionDecision\":\"deny\"*) exit 0;; esac; echo "no deny: $out"; exit 1' _ "$(mk "$1")" "$G"; }
allow() { check "allow: $1" 0 5 bash -c 'out=$(printf %s "$1" | "$2"); [ -z "$out" ]' _ "$(mk "$1")" "$G"; }

deny 'while pgrep -f myjob; do sleep 5; done'
deny 'until ! pgrep -f myjob >/dev/null; do sleep 2; done'
deny 'while pgrep -fl "julia.*run" > /dev/null; do sleep 1; done; echo done'
deny 'cd x && while pgrep -f "my job"; do sleep 1; done'
deny 'while true; do pgrep -f myjob || break; sleep 1; done'
deny 'while ps aux | grep myjob; do sleep 5; done'
deny 'while ps -ef | grep -q myjob; do sleep 5; done'
deny 'until ! ps aux | grep myjob | grep -v foo; do sleep 5; done'
deny "timeout 3 bash -c 'while pgrep -f myjob; do sleep 1; done'"
deny $'echo start\nwhile pgrep -f myjob\ndo sleep 1\ndone'
check "deny reason names agt-pwait" 0 5 bash -c "printf %s '$(mk 'while pgrep -f x; do :; done')' | $G | grep -q agt-pwait"

allow "while pgrep -f '[m]yjob'; do sleep 5; done"
allow 'while pgrep -x myjob; do sleep 5; done'
allow 'while pgrep -fx "sleep 100"; do sleep 5; done'
allow 'while kill -0 $pid 2>/dev/null; do sleep 5; done'
allow 'pgrep -f myjob'
allow 'pgrep -f myjob; echo ok'
allow 'echo "do not use while pgrep -f x loops"'
allow "printf '%s\n' 'until pgrep -f foo; do :; done' > note.txt"
allow 'while ps aux | grep -v grep | grep myjob; do sleep 5; done'
allow "while ps aux | grep '[m]yjob'; do sleep 5; done"
allow 'ps aux | grep myjob'
allow 'for i in 1 2 3; do echo $i; done'
allow 'while read l; do echo "$l"; done < file'
allow 'agt-pwait -f myjob'
allow 'wait $pid'
allow 'while pgrep -f foo; do sleep 1; done  # agt-guard: allow'
allow 'git commit -m "fix while pgrep -f loop"'

# regression: everything after the loop keyword was scanned, so a one-off pgrep -f after an
# unrelated loop was denied. Only the loop (up to its matching done) counts now.
allow 'while read l; do echo "$l"; done < file; pgrep -f myjob'
allow 'while read l; do echo "$l"; done; ps aux | grep myjob'
allow $'until make; do sleep 1; done\npgrep -f myjob'
allow 'while read l; do echo done; done; pgrep -f myjob'
deny 'while true; do for i in 1 2; do echo $i; done; pgrep -f myjob || break; sleep 1; done'
deny 'while read l; do echo "$l"; done < f; while pgrep -f myjob; do sleep 1; done'
deny 'while pgrep -f myjob; do sleep 1'   # no done (unfinished): scan to the end

# fail open
check "fail-open: bad JSON" 0 5 bash -c "echo 'not json {' | $G"
check "fail-open: empty stdin" 0 5 bash -c "$G </dev/null"
check "fail-open: no command field" 0 5 bash -c "echo '{\"tool_name\":\"Bash\",\"tool_input\":{}}' | $G"
check "fail-open: no jq on PATH" 0 5 bash -c "mkdir -p \"\$TMPDIR_T\" 2>/dev/null; printf %s '$(mk 'while pgrep -f x; do :; done')' | PATH=/nonexistent /bin/bash $G"
check "other tool ignored" 0 5 bash -c "echo '{\"tool_name\":\"Read\",\"tool_input\":{\"command\":\"while pgrep -f x; do :; done\"}}' | $G | wc -c | grep -qx 0"
check "AGT_GUARD=off bypass" 0 5 bash -c "printf %s '$(mk 'while pgrep -f x; do :; done')' | AGT_GUARD=off $G | wc -c | grep -qx 0"
t_done
