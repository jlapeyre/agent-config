#!/usr/bin/env bash
# Install agent-config: make the symlinks listed in links.txt (idempotent).
# Runs on stock macOS /bin/bash 3.2 and Linux with no GNU-only tools required.
set -euo pipefail
shopt -s nullglob

usage() {
  cat <<'EOF'
usage: install.sh [-n|--dry-run] [--check | --uninstall] [-h|--help]

Make the symlinks listed in links.txt (next to this script), so the files in this checkout
become the live configuration for Claude Code, Codex CLI, Gemini CLI/Antigravity, and
~/.local/bin, and non-destructively merge baseline settings (cleanupPeriodDays=365 and
the agt-guard-bash PreToolUse hook) into ~/.claude/settings.json. Idempotent: run again
after adding files or moving the checkout.

Options:
  -n, --dry-run   print the actions; change nothing
  --check         report only; exit 1 if any link or setting needs install.sh
  --uninstall     remove links pointing into this repo and the agt-guard-bash hook entry;
                  never touches real files or unrelated settings
  -h, --help      show this help

One line per item: ok, link (created), relink (was a symlink elsewhere, or dangling),
backup (a real file or directory is moved to ${XDG_STATE_HOME:-~/.local/state}/
agent-config/backup/<time>/<path under ~>, then linked), prune (dangling link into this
repo), update (non-destructive merge into ~/.claude/settings.json), skip (glob with no
match); unlink and keep with --uninstall.

Exit status: 0 ok, 1 --check found problems or an entry failed, 2 usage error.
EOF
}

misuse() {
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

# Portable canonical path resolver (no GNU readlink -f needed).
realpath_of() {
  local p=$1 dir base target
  while [ -L "$p" ]; do
    dir=$(cd -P -- "$(dirname -- "$p")" 2>/dev/null && pwd -P) || break
    target=$(readlink -- "$p") || break
    case $target in /*) p=$target ;; *) p=$dir/$target ;; esac
  done
  if [ -d "$p" ]; then
    (cd -P -- "$p" 2>/dev/null && pwd -P) || printf '%s' "$p"
  else
    dir=$(cd -P -- "$(dirname -- "$p")" 2>/dev/null && pwd -P) || { printf '%s' "$p"; return; }
    base=$(basename -- "$p")
    printf '%s/%s' "$dir" "$base"
  fi
}

root=$(dirname -- "$(realpath_of "$0")")
manifest=$root/links.txt
[ -f "$manifest" ] || { echo "install.sh: missing $manifest" >&2; exit 2; }
broot=${XDG_STATE_HOME:-$HOME/.local/state}/agent-config/backup
bdir=$broot/$(date +%Y%m%d-%H%M%S)
changes=0 errors=0 backed_up=0

say() { printf '%-7s %s\n' "$1" "$2"; }
err() { printf 'error   %s\n' "$1" >&2; errors=$((errors + 1)); }
run() { [ "$dry" = 1 ] || "$@"; }
# shellcheck disable=SC2088  # literal ~ for display
tilde() { case $1 in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf %s "$1" ;; esac; }
rel() { case $1 in "$root"/*) printf '%s' "${1#"$root"/}" ;; *) printf '%s' "$1" ;; esac; }
into_repo() { case $1 in "$root" | "$root"/*) return 0 ;; esac; return 1; }
changed() { changes=$((changes + 1)); }

backup_path() {
  local r b i=1
  case $1 in "$HOME"/*) r=${1#"$HOME"/} ;; *) r=${1#/} ;; esac
  b=$bdir/$r
  while [ -e "$b" ] || [ -L "$b" ]; do b=$bdir/$r.$i; i=$((i + 1)); done
  printf '%s' "$b"
}

link_one() {
  local src=$1 dest=$2 cur b
  if [ -L "$dest" ]; then
    cur=$(readlink -- "$dest")
    if [ "$cur" = "$src" ]; then say ok "$(tilde "$dest")"; return; fi
    [ -e "$dest" ] || cur="$cur, dangling"
    say relink "$(tilde "$dest") -> $(rel "$src") (was -> $cur)"
    run ln -sfn -- "$src" "$dest"
  elif [ -e "$dest" ]; then
    if into_repo "$(realpath_of "$dest")"; then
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

prune_one() {
  local l=$1 t
  { [ -L "$l" ] && ! [ -e "$l" ]; } || return 0
  t=$(readlink -- "$l")
  into_repo "$t" || return 0
  say prune "$(tilde "$l") (-> $(rel "$t"), gone)"
  run rm -f -- "$l"
  changed "$l"
}

prune_dir() {
  local l
  [ -d "$1" ] || return 0
  for l in "$1"/*; do prune_one "$l"; done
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
      # shellcheck disable=SC2206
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

# Clean up dangling links left behind by retired items from earlier versions
prune_dir "$HOME/.claude/hooks"
prune_one "$HOME/.claude/agents"

# Non-destructive JSON merge for ~/.claude/settings.json:
# - install: ensures cleanupPeriodDays >= 365, registers agt-guard-bash PreToolUse hook,
#   and prunes any retired agt-log-web PostToolUse hook entry.
# - uninstall: removes the agt-guard-bash PreToolUse hook entry; keeps all other settings.
sync_claude_settings() {
  if ! command -v python3 >/dev/null 2>&1; then
    if [ "$mode" != uninstall ]; then
      err "python3 not found: skipped ~/.claude/settings.json merge"
    fi
    return
  fi
  local rc=0
  python3 - "$HOME/.claude/settings.json" "$bdir/.claude/settings.json" "$mode" "$dry" <<'PY' || rc=$?
import json, os, shutil, sys, tempfile
from pathlib import Path

settings_path = Path(sys.argv[1])
backup_path = Path(sys.argv[2])
mode = sys.argv[3]
dry = sys.argv[4] == "1"

GUARD_CMD = "$HOME/.claude/hooks/agt-guard-bash"
MIN_CLEANUP_DAYS = 365


def is_hook_cmd(entry: object, suffix: str) -> bool:
    if not isinstance(entry, dict):
        return False
    cmd = entry.get("command")
    return isinstance(cmd, str) and (cmd == suffix or cmd.endswith("/" + suffix))


def has_hook(entries: object, suffix: str) -> bool:
    if not isinstance(entries, list):
        return False
    for group in entries:
        if not isinstance(group, dict):
            continue
        for h in group.get("hooks", []) or []:
            if is_hook_cmd(h, suffix):
                return True
    return False


def strip_hook(entries: list, suffix: str) -> tuple[list, bool]:
    changed = False
    new_groups = []
    for group in entries:
        if not isinstance(group, dict) or not isinstance(group.get("hooks"), list):
            new_groups.append(group)
            continue
        kept = [h for h in group["hooks"] if not is_hook_cmd(h, suffix)]
        if len(kept) != len(group["hooks"]):
            changed = True
            if kept:
                g = dict(group)
                g["hooks"] = kept
                new_groups.append(g)
        else:
            new_groups.append(group)
    return new_groups, changed


if settings_path.exists():
    try:
        raw = settings_path.read_text(encoding="utf-8")
        data = json.loads(raw) if raw.strip() else {}
    except Exception as e:
        print(f"error   ~/.claude/settings.json: invalid JSON ({e}); not modified", file=sys.stderr)
        sys.exit(1)
    if not isinstance(data, dict):
        print("error   ~/.claude/settings.json: top-level JSON is not an object; not modified", file=sys.stderr)
        sys.exit(1)
else:
    if mode == "uninstall":
        sys.exit(0)
    data = {}

notes: list[str] = []

if mode == "uninstall":
    hooks = data.get("hooks")
    if isinstance(hooks, dict) and isinstance(hooks.get("PreToolUse"), list):
        new_pre, removed = strip_hook(hooks["PreToolUse"], "agt-guard-bash")
        if removed:
            if new_pre:
                hooks["PreToolUse"] = new_pre
            else:
                del hooks["PreToolUse"]
            if not hooks:
                del data["hooks"]
            notes.append("remove agt-guard-bash hook")
else:
    cur_days = data.get("cleanupPeriodDays")
    if not (isinstance(cur_days, int) and not isinstance(cur_days, bool) and cur_days >= MIN_CLEANUP_DAYS):
        data["cleanupPeriodDays"] = MIN_CLEANUP_DAYS
        notes.append(f"cleanupPeriodDays={MIN_CLEANUP_DAYS}")

    hooks = data.get("hooks")
    if hooks is None:
        hooks = {}
        data["hooks"] = hooks
    if not isinstance(hooks, dict):
        print("error   ~/.claude/settings.json: 'hooks' is not a JSON object; not modified", file=sys.stderr)
        sys.exit(1)

    pre = hooks.get("PreToolUse")
    if pre is None:
        pre = []
        hooks["PreToolUse"] = pre
    if not isinstance(pre, list):
        print("error   ~/.claude/settings.json: 'hooks.PreToolUse' is not a JSON list; not modified", file=sys.stderr)
        sys.exit(1)

    if not has_hook(pre, "agt-guard-bash"):
        pre.append({
            "matcher": "Bash",
            "hooks": [{"type": "command", "command": GUARD_CMD}],
        })
        notes.append("register agt-guard-bash hook")

    # Prune retired agt-log-web entry if the hook file is gone
    log_web_file = settings_path.parent / "hooks" / "agt-log-web"
    post = hooks.get("PostToolUse")
    if isinstance(post, list) and not log_web_file.exists():
        new_post, removed_lw = strip_hook(post, "agt-log-web")
        if removed_lw:
            if new_post:
                hooks["PostToolUse"] = new_post
            else:
                del hooks["PostToolUse"]
            notes.append("prune retired agt-log-web hook")

if not notes:
    if settings_path.exists():
        print("ok      ~/.claude/settings.json")
    sys.exit(0)

print(f"update  ~/.claude/settings.json ({', '.join(notes)})")
if dry:
    sys.exit(10)

try:
    settings_path.parent.mkdir(parents=True, exist_ok=True)
    if settings_path.exists():
        backup_path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(str(settings_path), str(backup_path))
    fd, tmp_name = tempfile.mkstemp(prefix=".settings.", dir=str(settings_path.parent))
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
            f.write("\n")
        if settings_path.exists():
            shutil.copymode(str(settings_path), str(tmp_path))
        os.replace(str(tmp_path), str(settings_path))
    except Exception:
        try:
            tmp_path.unlink()
        except OSError:
            pass
        raise
except Exception as e:
    print(f"error   ~/.claude/settings.json: could not write ({e})", file=sys.stderr)
    sys.exit(1)

sys.exit(10)
PY
  if [ "$rc" = 10 ]; then
    changed "$HOME/.claude/settings.json"
    [ ! -e "$bdir/.claude/settings.json" ] || backed_up=1
  elif [ "$rc" != 0 ]; then
    errors=$((errors + 1))
  fi
}

sync_claude_settings

if [ "$mode" = check ]; then
  if [ "$changes" = 0 ]; then echo "check: all links and settings ok"; else echo "check: $changes item(s) need install.sh"; fi
elif [ "$dry" = 1 ]; then
  echo "dry run: $changes change(s) needed, nothing changed"
else
  echo "done: $changes change(s)"
  [ "$backed_up" = 0 ] || echo "backups in $(tilde "$bdir")"
fi
if [ "$mode" = uninstall ]; then
  if [ -d "$broot" ]; then echo "backups (not restored) are in $(tilde "$broot")/"
  else echo "backups: none (would be in $(tilde "$broot")/)"; fi
fi

if [ "$mode" != uninstall ]; then
  command -v python3 >/dev/null 2>&1 || echo "warning: python3 not found on PATH (required by agt helpers and hook)" >&2
  case :$PATH: in
    *:"$HOME/.local/bin":* | *:"$HOME/.local/bin"/:*) ;;
    *) echo "warning: ~/.local/bin is not on PATH (add it to run agt helpers)" >&2 ;;
  esac
fi

[ "$errors" = 0 ] || exit 1
[ "$mode" != check ] || [ "$changes" = 0 ] || exit 1
exit 0
