#!/usr/bin/env bash
# Install agent-config: make the symlinks listed in links.txt (idempotent). See README.md.
set -euo pipefail
shopt -s nullglob
usage() {
  cat <<'EOF'
usage: install.sh [-n|--dry-run] [--check | --uninstall] [-h|--help]

Make the symlinks listed in links.txt (next to this script), so the files in this checkout
become the live configuration. Idempotent: run it again after adding files or moving the
checkout.

Options:
  -n, --dry-run   print the actions; change nothing
  --check         report only; exit 1 if any link is missing, wrong or broken
  --uninstall     remove the links that point into this repo; never touches real files
  -h, --help      show this help

One line per link: ok, link (created), relink (was a symlink elsewhere, or dangling),
backup (a real file or directory is moved to ${XDG_STATE_HOME:-~/.local/state}/
agent-config/backup/<time>/<path under ~>, then linked), prune (dangling link into this
repo in a glob destination directory), skip (glob with no match); unlink and keep with
--uninstall.

First, except with --uninstall, bin/agt-doctor checks the prerequisites (bash 4.4+ and GNU
tools first in PATH, jq, pandoc, ...) and prints one line per problem plus the commands that
fix them. It only warns: the links need none of these tools, and the exit status is the same.

Exit status: 0 ok, 1 --check found problems or an entry failed, 2 usage error.
EOF
}
misuse() { # MESSAGE: print it, the synopsis and a --help hint to stderr; exit 2
  echo "install.sh: $1" >&2
  usage | sed '/^$/,$d' >&2
  echo "Try 'install.sh --help' for more information." >&2
  exit 2
}
mode=install dry=0
while [ $# -gt 0 ]; do
  case $1 in
    -n | --dry-run) dry=1 ;;
    --check) [ "$mode" = install ] || misuse "--check and --uninstall exclude each other"; mode=check ;;
    --uninstall) [ "$mode" = install ] || misuse "--check and --uninstall exclude each other"; mode=uninstall ;;
    -h | --help) usage; exit 0 ;;
    -*) misuse "unknown option $1" ;;
    *) misuse "unexpected argument '$1'" ;;
  esac
  shift
done
[ "$mode" != check ] || dry=1
# Prerequisites first: bin/agt-doctor is bash 3.2-safe and found without readlink -f, so a Mac
# with /bin/bash 3.2 or BSD tools first in PATH gets its report before anything else runs.
# Warn only: the links need none of those tools. Keep this script bash 3.2-safe too.
prereqs=ok
if [ "$mode" != uninstall ]; then "$(dirname -- "$0")/bin/agt-doctor" || prereqs=missing; fi
root=$(dirname -- "$(readlink -f -- "$0")")
manifest=$root/links.txt
[ -f "$manifest" ] || { echo "install.sh: missing $manifest" >&2; exit 2; }
broot=${XDG_STATE_HOME:-$HOME/.local/state}/agent-config/backup
bdir=$broot/$(date +%Y%m%d-%H%M%S)
changes=0 errors=0 backed_up=0 hook_changed=0

say() { printf '%-7s %s\n' "$1" "$2"; }
err() { printf 'error   %s\n' "$1" >&2; errors=$((errors + 1)); }
run() { [ "$dry" = 1 ] || "$@"; }
# shellcheck disable=SC2088  # literal ~ for display
tilde() { case $1 in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf %s "$1" ;; esac; }
rel() { case $1 in "$root"/*) printf %s "${1#"$root"/}" ;; *) printf %s "$1" ;; esac; }
into_repo() { case $1 in "$root" | "$root"/*) return 0 ;; esac; return 1; }
changed() {
  changes=$((changes + 1))
  case $1 in "$HOME"/.claude/hooks/*) hook_changed=1 ;; esac
}
# backup_path DEST: a free path under $bdir for DEST (path under $HOME kept)
backup_path() {
  local r b i=1
  case $1 in "$HOME"/*) r=${1#"$HOME"/} ;; *) r=${1#/} ;; esac
  b=$bdir/$r
  while [ -e "$b" ] || [ -L "$b" ]; do b=$bdir/$r.$i; i=$((i + 1)); done
  printf %s "$b"
}

# link_one SRC DEST: make DEST a symlink to SRC (an absolute path in the repo).
# Tests -L before -e, so an existing symlink (even to a directory) is replaced, never followed.
link_one() {
  local src=$1 dest=$2 cur b
  if [ -L "$dest" ]; then
    cur=$(readlink -- "$dest")
    if [ "$cur" = "$src" ]; then say ok "$(tilde "$dest")"; return; fi
    [ -e "$dest" ] || cur="$cur, dangling"
    say relink "$(tilde "$dest") -> $(rel "$src") (was -> $cur)"
    run ln -sfn -- "$src" "$dest"
  elif [ -e "$dest" ]; then
    if into_repo "$(readlink -f -- "$dest")"; then
      err "$(tilde "$dest") resolves into this repo through a symlinked parent; skipped"; return
    fi
    b=$(backup_path "$dest")
    say backup "$(tilde "$dest") moved to $(tilde "$b"), then linked -> $(rel "$src")"
    if [ "$dry" = 0 ]; then
      mkdir -p -- "$(dirname -- "$b")"
      mv -- "$dest" "$b"
      if [ -e "$dest" ] || [ -L "$dest" ]; then err "$(tilde "$dest") still exists after backup"; return; fi
      ln -s -- "$src" "$dest"
    fi
    backed_up=1
  else
    say link "$(tilde "$dest") -> $(rel "$src")"
    run mkdir -p -- "$(dirname -- "$dest")"
    run ln -s -- "$src" "$dest"
  fi
  changed "$dest"
}

# unlink_one DEST: remove DEST if it is a symlink into the repo; report anything else kept.
unlink_one() {
  local dest=$1 t
  if [ -L "$dest" ]; then
    t=$(readlink -- "$dest")
    if into_repo "$t"; then
      say unlink "$(tilde "$dest") (was -> $(rel "$t"))"
      run rm -f -- "$dest"
      changed "$dest"
    else
      say keep "$(tilde "$dest") (symlink to $t, not into this repo)"
    fi
  elif [ -e "$dest" ]; then
    say keep "$(tilde "$dest") (not a symlink)"
  fi
}

# prune_dir DIR: remove dangling symlinks in DIR that point into the repo
prune_dir() {
  local l t
  [ -d "$1" ] || return 0
  for l in "$1"/*; do
    { [ -L "$l" ] && ! [ -e "$l" ]; } || continue
    t=$(readlink -- "$l")
    into_repo "$t" || continue
    say prune "$(tilde "$l") (-> $(rel "$t"), gone)"
    run rm -f -- "$l"
    changed "$l"
  done
}

entry() { if [ "$mode" = uninstall ]; then unlink_one "$2"; else link_one "$1" "$2"; fi; }

[ "$dry" = 0 ] || [ "$mode" = check ] || echo "dry run: nothing will be changed"
say repo "$root"
n=0 line=
while IFS= read -r line <&3 || [ -n "$line" ]; do
  n=$((n + 1))
  src='' dest='' extra=''
  read -r src dest extra <<<"$line" || true
  case $src in '' | '#'*) continue ;; esac
  case $extra in '' | '#'*) ;; *) err "links.txt:$n: expected '<source> <destination>'"; continue ;; esac
  [ -n "$dest" ] || { err "links.txt:$n: no destination for $src"; continue; }
  # shellcheck disable=SC2088  # a literal leading ~ in links.txt means $HOME
  case $dest in '~') dest=$HOME ;; '~/'*) dest=$HOME/${dest#'~/'} ;; esac
  case $dest in /?*) dest=${dest%/} ;; *) err "links.txt:$n: destination must start with / or ~/: $dest"; continue ;; esac
  case /$src/ in //* | */../*) err "links.txt:$n: source must be inside the repo: $src"; continue ;; esac
  case $src in
    *'*'*)
      # shellcheck disable=SC2206  # intentional glob expansion of the manifest pattern
      matches=("$root"/$src)
      [ ${#matches[@]} != 0 ] || say skip "$(tilde "$dest")/ (no match for $src)"
      for m in ${matches[@]+"${matches[@]}"}; do entry "$m" "$dest/${m##*/}"; done
      prune_dir "$dest"
      ;;
    *)
      if [ -e "$root/$src" ] || [ -L "$root/$src" ]; then entry "$root/$src" "$dest"
      else err "links.txt:$n: no such source: $src"; fi
      ;;
  esac
done 3<"$manifest"

if [ "$mode" = check ]; then
  if [ "$changes" = 0 ]; then echo "check: all links ok"; else echo "check: $changes link(s) need install.sh"; fi
elif [ "$dry" = 1 ]; then
  echo "dry run: $changes change(s) needed, nothing changed"
else
  echo "done: $changes change(s)"
  [ "$backed_up" = 0 ] || echo "backups in $(tilde "$bdir")"
  if [ "$hook_changed" = 1 ] && [ "$mode" = install ]; then
    echo "note: settings.json is not managed by install.sh. Register the hooks in ~/.claude/settings.json"
    echo "      (see README or each hook's --help):"
    echo "      \$HOME/.claude/hooks/agt-guard-bash  PreToolUse, matcher Bash"
    echo "      \$HOME/.claude/hooks/agt-log-web     PostToolUse, matcher WebFetch|WebSearch (optional)"
  fi
  if [ "$hook_changed" = 1 ] && [ "$mode" = uninstall ]; then
    echo "note: remove the agt-guard-bash and agt-log-web hook entries from ~/.claude/settings.json"
    echo "      (their files are gone)."
  fi
fi
if [ "$mode" = uninstall ]; then
  if [ -d "$broot" ]; then echo "backups (not restored) are in $(tilde "$broot")/"
  else echo "backups: none (would be in $(tilde "$broot")/)"; fi
fi
[ "$prereqs" = ok ] ||
  echo "warning: prerequisites missing (need/path lines at the top; the links work without them); check again with $(tilde "$root")/bin/agt-doctor"
[ "$errors" = 0 ] || exit 1
[ "$mode" != check ] || [ "$changes" = 0 ] || exit 1
exit 0
