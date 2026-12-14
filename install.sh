#!/usr/bin/env bash
# Symlink bin/agt* into a bin directory (default ~/.local/bin). Idempotent.
set -eu
dest=${1:-$HOME/.local/bin}
root=$(cd "$(dirname -- "$(readlink -f -- "$0")")" && pwd)
mkdir -p "$dest"
for f in "$root"/bin/agt*; do ln -sfn "$f" "$dest/$(basename "$f")"; echo "linked $dest/$(basename "$f")"; done
# The Claude Code hook guard is not on PATH. settings.json should name the stable path
# $HOME/.claude/hooks/agt-guard-bash, a symlink to $root/hooks/agt-guard-bash (not made here).
echo "hook guard: ln -sfn $root/hooks/agt-guard-bash ~/.claude/hooks/agt-guard-bash"
echo "            then register \$HOME/.claude/hooks/agt-guard-bash in ~/.claude/settings.json (see README)"
