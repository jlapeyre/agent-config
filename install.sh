#!/usr/bin/env bash
# Symlink bin/agt* into a bin directory (default ~/.local/bin). Idempotent.
set -eu
dest=${1:-$HOME/.local/bin}
root=$(cd "$(dirname -- "$(readlink -f -- "$0")")" && pwd)
mkdir -p "$dest"
for f in "$root"/bin/agt*; do ln -sfn "$f" "$dest/$(basename "$f")"; echo "linked $dest/$(basename "$f")"; done
