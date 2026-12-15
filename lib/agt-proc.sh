# shellcheck shell=bash
# Shared process helpers: self-match-safe process lookup. Source, do not execute.
# ps-based, one code path for Linux (procps) and macOS (BSD ps): every lookup is one ps call.

agt_root() { # directory of the repo, resolving symlinks
  local s=${BASH_SOURCE[1]:-$0}
  s=$(readlink -f -- "$s") && dirname -- "$(dirname -- "$s")"
}

agt_exists() { # PID exists, zombies included (ps, not kill -0: that fails on other users' PIDs)
  [ -n "$(ps -p "$1" -o pid= 2>/dev/null)" ]
}

agt_ppid_of() { # PID -> parent PID (rc 1 if gone)
  local pp
  pp=$(ps -o ppid= -p "$1" 2>/dev/null)
  pp=${pp//[[:space:]]/}
  [ -n "$pp" ] || return 1
  echo "$pp"
}

agt_state_of() { # PID -> state letter (rc 1 if gone)
  local st
  st=$(ps -o stat= -p "$1" 2>/dev/null)
  st=${st//[[:space:]]/}
  [ -n "$st" ] || return 1
  echo "${st:0:1}"
}

_AGT_ANC=" "
agt_init_ancestors() { # ancestors of this script (including itself)
  local p=$$
  _AGT_ANC=" "
  while [ "${p:-0}" -gt 1 ]; do
    _AGT_ANC+="$p "
    p=$(agt_ppid_of "$p") || break
  done
}

agt_is_ours() { # PID is an ancestor of, or a descendant of, this script
  local p=$1
  case $_AGT_ANC in *" $p "*) return 0 ;; esac
  while [ "${p:-0}" -gt 1 ]; do
    [ "$p" = "$$" ] && return 0
    p=$(agt_ppid_of "$p") || return 1
  done
  return 1
}

agt_candidates() { # MODE TARGET -> PIDs (p: pid, x: exact name, f: cmdline regex)
  case $1 in
    p) agt_exists "$2" && echo "$2" ;;
    x) pgrep -x -- "$2" ;;
    f) pgrep -f -- "$2" ;;
  esac
  return 0
}

agt_alive() { # MODE TARGET -> live PIDs, excluding ourselves and zombies
  local c st
  agt_init_ancestors
  for c in $(agt_candidates "$1" "$2"); do
    agt_is_ours "$c" && continue
    st=$(agt_state_of "$c") || continue
    case $st in Z | X | x) continue ;; esac
    echo "$c"
  done
}

agt_cmdline() { # PID -> truncated command line
  local c
  c=$(ps -ww -o args= -p "$1" 2>/dev/null)
  [ -n "$c" ] || c="[$(ps -o comm= -p "$1" 2>/dev/null)]"
  printf '%s\n' "${c:0:${2:-200}}"
}
