#!/usr/bin/env bash
# Tests for install.sh: links.txt manifest, backup, relink, prune, dry run, --check, --uninstall.
# Runs a copy of the repo with HOME set to temp dirs; never touches the real HOME.
# shellcheck disable=SC2016
# shellcheck source=lib.sh
. "$(dirname -- "$0")/lib.sh"
d=$(readlink -f -- "$(mktemp -d)"); trap 'rm -rf "$d"' EXIT
export HOME=$d/home0
unset XDG_STATE_HOME
R=$d/repo; mkdir -p "$R"
for x in install.sh links.txt VERSION shared claude hooks bin lib; do
  if [ -e "$T_ROOT/$x" ]; then cp -a "$T_ROOT/$x" "$R/"; fi
done
I=$R/install.sh
newhome() { export HOME=$d/home$1; mkdir -p "$HOME"; }
lnk() { [ -L "$1" ] && [ "$(readlink -- "$1")" = "$2" ]; }   # DEST is a symlink to exactly TARGET
gone() { ! { [ -e "$1" ] || [ -L "$1" ]; }; }
realfile() { [ -f "$1" ] && ! [ -L "$1" ]; }
snap() { (cd "$HOME" && find . -printf '%p %y %l\n' | sort); }

# usage
check "-h -> 0" 0 1 "$I" -h
expect "usage text" "usage: install.sh"
check "bad option -> 2" 2 1 "$I" --bogus
check "--check with --uninstall -> 2" 2 1 "$I" --check --uninstall
check "old target-dir argument rejected -> 2" 2 1 "$I" "$d/bin"

# fresh install with the real links.txt
newhome 1
check "fresh: --check before install -> 1" 1 5 "$I" --check
check "fresh install" 0 5 "$I"
expect "fresh: link reported" "link    ~/.claude/CLAUDE.md -> claude/CLAUDE.md"
expect "fresh: hook reminder" "\$HOME/.claude/hooks/agt-guard-bash"
expect "fresh: log hook reminder" "\$HOME/.claude/hooks/agt-log-web"
check "fresh: ~/.agents/AGENTS.md" 0 1 lnk "$HOME/.agents/AGENTS.md" "$R/shared/AGENTS.md"
check "fresh: ~/.agents/profiles (dir link)" 0 1 lnk "$HOME/.agents/profiles" "$R/shared/profiles"
check "fresh: ~/.claude/CLAUDE.md" 0 1 lnk "$HOME/.claude/CLAUDE.md" "$R/claude/CLAUDE.md"
check "fresh: ~/.claude/agents (dir link)" 0 1 lnk "$HOME/.claude/agents" "$R/claude/agents"
check "fresh: ~/.claude/rules (dir link)" 0 1 lnk "$HOME/.claude/rules" "$R/claude/rules"
check "fresh: hook link" 0 1 lnk "$HOME/.claude/hooks/agt-guard-bash" "$R/hooks/agt-guard-bash"
check "fresh: log hook link" 0 1 lnk "$HOME/.claude/hooks/agt-log-web" "$R/hooks/agt-log-web"
check "fresh: every bin/* in ~/.local/bin" 0 1 bash -c \
  'for f in "$1"/bin/*; do [ "$(readlink "$2/.local/bin/${f##*/}")" = "$f" ] || exit 1; done' _ "$R" "$HOME"
check "fresh: no backup dir" 0 1 gone "$HOME/.local/state"
check "re-run is idempotent" 0 5 "$I"
expect "re-run: ok" "ok      ~/.claude/CLAUDE.md"
expect "re-run: 0 changes" "done: 0 change(s)"
check "re-run: no actions, no reminder" 1 1 grep -Eq '^(link|relink|backup|prune) |^note:' <<<"$T_OUT"
check "--check clean -> 0" 0 5 "$I" --check
expect "--check: all ok" "check: all links ok"
rm "$HOME/.local/bin/agt-ps"
check "--check missing link -> 1" 1 5 "$I" --check
expect "--check reports the missing link" "link    ~/.local/bin/agt-ps"
check "--check changes nothing" 0 1 gone "$HOME/.local/bin/agt-ps"
ln -sfn "$d/nowhere" "$HOME/.claude/CLAUDE.md"
check "--check broken link -> 1" 1 5 "$I" --check
expect "--check shows dangling" "(was -> $d/nowhere, dangling)"
check "repair" 0 5 "$I"
check "--check after repair -> 0" 0 5 "$I" --check

# real file and real directory at a destination are backed up, then linked
newhome 2
mkdir -p "$HOME/.claude/agents" "$HOME/.local/bin"
echo mine > "$HOME/.claude/CLAUDE.md"; echo agent > "$HOME/.claude/agents/my.md"; echo realbin > "$HOME/.local/bin/agt-ps"
check "backup install" 0 5 "$I"
expect "backup reported" "backup  ~/.claude/CLAUDE.md moved to ~/.local/state/agent-config/backup/"
expect "backup location printed" "backups in ~/.local/state/agent-config/backup/"
B=("$HOME"/.local/state/agent-config/backup/*)
check "backup: one timestamp dir" 0 1 test "${#B[@]}" = 1
check "backup: file content kept" 0 1 grep -qx mine "${B[0]}/.claude/CLAUDE.md"
check "backup: directory content kept" 0 1 grep -qx agent "${B[0]}/.claude/agents/my.md"
check "backup: glob member file kept" 0 1 grep -qx realbin "${B[0]}/.local/bin/agt-ps"
check "backup: CLAUDE.md linked" 0 1 lnk "$HOME/.claude/CLAUDE.md" "$R/claude/CLAUDE.md"
check "backup: agents linked" 0 1 lnk "$HOME/.claude/agents" "$R/claude/agents"
check "backup: agt-ps linked" 0 1 lnk "$HOME/.local/bin/agt-ps" "$R/bin/agt-ps"
check "backup: nothing written into the repo" 0 1 gone "$R/claude/agents/my.md"
check "uninstall with backups" 0 5 "$I" --uninstall
expect "uninstall names backup dir" "backups (not restored) are in ~/.local/state/agent-config/backup/"
newhome 3
mkdir -p "$HOME/.claude"; echo x > "$HOME/.claude/CLAUDE.md"
check "XDG_STATE_HOME honored" 0 5 env XDG_STATE_HOME="$d/state" "$I"
check "backup under XDG_STATE_HOME" 0 1 bash -c 'grep -qx x "$1"/agent-config/backup/*/.claude/CLAUDE.md' _ "$d/state"
check "no default state dir with XDG_STATE_HOME" 0 1 gone "$HOME/.local/state"

# foreign and dangling symlinks are relinked; the foreign target is untouched
newhome 4
mkdir -p "$d/foreign/rules" "$HOME/.claude" "$HOME/.agents"; echo keep > "$d/foreign/rules/x.md"
ln -s "$d/foreign/rules" "$HOME/.claude/rules"
ln -s "$d/nowhere" "$HOME/.agents/AGENTS.md"
check "relink install" 0 5 "$I"
expect "relink shows old target" "relink  ~/.claude/rules -> claude/rules (was -> $d/foreign/rules)"
expect "relink dangling" "relink  ~/.agents/AGENTS.md -> shared/AGENTS.md (was -> $d/nowhere, dangling)"
check "relinked rules" 0 1 lnk "$HOME/.claude/rules" "$R/claude/rules"
check "relinked AGENTS.md" 0 1 lnk "$HOME/.agents/AGENTS.md" "$R/shared/AGENTS.md"
check "foreign dir untouched" 0 1 grep -qx keep "$d/foreign/rules/x.md"
check "no link made inside the foreign dir" 0 1 gone "$d/foreign/rules/rules"
check "symlinks are not backed up" 0 1 gone "$HOME/.local/state"

# dry run changes nothing
newhome 5
mkdir -p "$HOME/.claude"; echo mine > "$HOME/.claude/CLAUDE.md"; ln -s "$d/nowhere" "$HOME/.claude/rules"
before=$(snap)
check "dry run -> 0" 0 5 "$I" -n
expect "dry run: would back up" "backup  ~/.claude/CLAUDE.md"
expect "dry run: would relink" "relink  ~/.claude/rules"
expect "dry run: would link" "link    ~/.claude/agents"
expect "dry run: summary" "nothing changed"
check "dry run: HOME unchanged" 0 1 test "$before" = "$(snap)"
check "--dry-run long form" 0 5 "$I" --dry-run
check "--dry-run: HOME unchanged" 0 1 test "$before" = "$(snap)"

# uninstall removes only links into the repo
newhome 6
check "install before uninstall" 0 5 "$I"
rm "$HOME/.claude/CLAUDE.md"; echo mine > "$HOME/.claude/CLAUDE.md"
ln -sfn /bin/true "$HOME/.local/bin/agt-ps"
ln -s /bin/sh "$HOME/.local/bin/other"
echo own > "$HOME/.local/bin/mytool"
before=$(snap)
check "uninstall -n" 0 5 "$I" --uninstall -n
expect "uninstall -n: would unlink" "unlink  ~/.agents/AGENTS.md"
check "uninstall -n: HOME unchanged" 0 1 test "$before" = "$(snap)"
check "uninstall" 0 5 "$I" --uninstall
expect "uninstall: unlink reported" "unlink  ~/.claude/agents (was -> claude/agents)"
expect "uninstall: real file kept" "keep    ~/.claude/CLAUDE.md (not a symlink)"
expect "uninstall: foreign link kept" "keep    ~/.local/bin/agt-ps (symlink to /bin/true"
expect "uninstall: hook note" "remove the agt-guard-bash and agt-log-web hook entries"
expect "uninstall: backup location" "backups: none (would be in ~/.local/state/agent-config/backup/)"
check "uninstall: AGENTS.md link gone" 0 1 gone "$HOME/.agents/AGENTS.md"
check "uninstall: profiles link gone" 0 1 gone "$HOME/.agents/profiles"
check "uninstall: agents link gone" 0 1 gone "$HOME/.claude/agents"
check "uninstall: hook link gone" 0 1 gone "$HOME/.claude/hooks/agt-guard-bash"
check "uninstall: bin link gone" 0 1 gone "$HOME/.local/bin/agt-pwait"
check "uninstall: real CLAUDE.md kept" 0 1 grep -qx mine "$HOME/.claude/CLAUDE.md"
check "uninstall: foreign agt-ps link kept" 0 1 lnk "$HOME/.local/bin/agt-ps" /bin/true
check "uninstall: unrelated link kept" 0 1 lnk "$HOME/.local/bin/other" /bin/sh
check "uninstall: unrelated file kept" 0 1 grep -qx own "$HOME/.local/bin/mytool"
check "uninstall: repo intact" 0 1 realfile "$R/claude/agents/deep-worker.md"
check "uninstall again: nothing to do" 0 5 "$I" --uninstall
expect "uninstall again: 0 changes" "done: 0 change(s)"

# prune dangling links into the repo in a glob destination directory
newhome 7
cp "$R/bin/agt-ps" "$R/bin/agt-zz"
check "new glob match" 0 5 "$I"
expect "new glob match linked" "link    ~/.local/bin/agt-zz -> bin/agt-zz"
rm "$R/bin/agt-zz"
ln -s "$d/elsewhere" "$HOME/.local/bin/foreign-dangling"
check "--check sees a dangling repo link -> 1" 1 5 "$I" --check
expect "--check reports prune" "prune   ~/.local/bin/agt-zz"
check "prune" 0 5 "$I"
expect "prune reported" "prune   ~/.local/bin/agt-zz (-> bin/agt-zz, gone)"
check "pruned link gone" 0 1 gone "$HOME/.local/bin/agt-zz"
check "foreign dangling link kept" 0 1 lnk "$HOME/.local/bin/foreign-dangling" "$d/elsewhere"
check "--check after prune -> 0" 0 5 "$I" --check

# manifest parsing: comments, zero-match glob, trailing slash, bad entries
cp "$R/links.txt" "$d/links.orig"
cat >"$R/links.txt" <<'EOF'
# comment
   # indented comment

nomatch/*          ~/.zz
shared/AGENTS.md   ~/x/AGENTS.md   # trailing comment
claude/agents      ~/y/agents/
EOF
newhome 8
check "zero-match glob is fine" 0 5 "$I"
expect "zero-match skip reported" "skip    ~/.zz/ (no match for nomatch/*)"
check "zero-match: dest dir not created" 0 1 gone "$HOME/.zz"
check "trailing comment ok" 0 1 lnk "$HOME/x/AGENTS.md" "$R/shared/AGENTS.md"
check "trailing slash on dest ok" 0 1 lnk "$HOME/y/agents" "$R/claude/agents"
printf '%s\n' 'missing/file ~/m' 'shared/AGENTS.md' 'shared/AGENTS.md ~/a b' '../etc/passwd ~/p' \
  'claude/CLAUDE.md rel/path' 'claude/CLAUDE.md ~/ok/CLAUDE.md' >"$R/links.txt"
check "bad entries -> 1" 1 5 "$I"
expect "missing source" "links.txt:1: no such source: missing/file"
expect "no destination" "links.txt:2: no destination for shared/AGENTS.md"
expect "extra field" "links.txt:3: expected"
expect "source outside repo" "source must be inside the repo: ../etc/passwd"
expect "relative destination" "destination must start with / or ~/: rel/path"
check "good entry still linked" 0 1 lnk "$HOME/ok/CLAUDE.md" "$R/claude/CLAUDE.md"
cp "$d/links.orig" "$R/links.txt"

# a destination whose parent is a symlink into the repo is refused (repo file not moved)
newhome 9
mkdir -p "$HOME/.claude"; ln -s "$R/hooks" "$HOME/.claude/hooks"
check "symlinked parent into repo -> 1" 1 5 "$I"
expect "symlinked parent message" "resolves into this repo through a symlinked parent"
check "repo hook file not moved" 0 1 realfile "$R/hooks/agt-guard-bash"
t_done
