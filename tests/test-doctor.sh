#!/usr/bin/env bash
# Tests for bin/agt-doctor and the prerequisite report in install.sh. Stub PATH directories
# simulate missing tools, BSD tools (no --version), an old bash, Linux with and without
# apt-get, and macOS with Homebrew. Where /bin/bash is 3.x (macOS), install.sh and agt-doctor
# also run under it with the stock PATH. HOME is a temp dir; never touches the real HOME.
# shellcheck disable=SC2016  # literal $HOME and $PATH in expected output
# shellcheck source=lib.sh
. "$(dirname -- "$0")/lib.sh"
d=$(readlink -f -- "$(mktemp -d)"); trap 'rm -rf "$d"' EXIT
export HOME=$d/home; mkdir -p "$HOME/.local/bin"
unset HOMEBREW_PREFIX
L=$HOME/.local/bin
D=$T_ROOT/bin/agt-doctor
BV=${BASH_VERSION%%(*}
C=$d/repo; mkdir -p "$C"   # a copy of the repo for install.sh runs, as in test-install.sh
for x in install.sh links.txt VERSION shared claude hooks bin lib; do
  if [ -e "$T_ROOT/$x" ]; then cp -a "$T_ROOT/$x" "$C/"; fi
done
fake() { printf '#!/bin/sh\n%s\n' "$3" >"$1/$2"; chmod +x "$1/$2"; }   # DIR NAME BODY
GNU='readlink stat timeout date mv find xargs sed'
CMDS='git curl ps pgrep jq flock pandoc python3 pdftotext pdfinfo shellcheck'
# stub DIR OS: a fresh PATH directory in which every check passes: bash is the bash running
# these tests, the GNU tools answer --version, the other commands exist; uname prints OS.
stub() {
  rm -rf "$1"; mkdir -p "$1"
  ln -s "$BASH" "$1/bash"
  for t in $GNU $CMDS; do fake "$1" "$t" 'exit 0'; done
  fake "$1" uname "case \$1 in -m) echo arm64 ;; *) echo $2 ;; esac"
}
real() { local dir=$1 t; shift; for t; do rm -f "$dir/$t"; ln -s "$(command -v "$t")" "$dir/$t"; done; }  # DIR TOOL...
doc() { env PATH="$1" "$BASH" "$D"; }        # PATH: run agt-doctor with only that PATH
first() { printf %s "${1%%$'\n'*}"; }         # TEXT: its first line
oneline() { [ -n "$1" ] && [ "${1//$'\n'/}" = "$1" ]; }

# Linux, everything present: one ok line
S=$d/lin/bin; stub "$S" Linux
check "all present -> 0" 0 5 doc "$L:$S"
expect "ok line" "ok      all prerequisites found (bash $BV)"
check "nothing but the ok line" 0 1 oneline "$T_OUT"

# Linux with apt-get: missing tools, a BSD-like sed, ~/.local/bin not on PATH
fake "$S" apt-get 'exit 0'; fake "$S" sed 'exit 1'; rm "$S/timeout" "$S/jq" "$S/pandoc"
check "problems -> 1" 1 5 doc "$S"
expect "missing GNU tool" "need    GNU coreutils first in PATH (missing: timeout)"
expect "tool without --version" "need    GNU sed first in PATH (not GNU: sed)"
expect "jq for the guard hook" "need    jq (agt-guard-bash hook"
expect "pandoc for agt-fetch" "need    pandoc (agt-fetch)"
expect "path line for ~/.local/bin" "path    ~/.local/bin is not on PATH"
expect "apt-get line, Debian names" "fix     sudo apt-get install coreutils sed jq pandoc"
expect "profile line" 'fix     sh/bash/zsh profile: export PATH="$HOME/.local/bin:$PATH"'
expect "fish line" "fix     fish, run once: fish_add_path -m ~/.local/bin"
check "no ok line" 1 1 grep -q '^ok ' <<<"$T_OUT"
check "with ~/.local/bin on PATH -> still 1" 1 5 doc "$L:$S"
check "with ~/.local/bin on PATH: no PATH fix" 1 1 grep -Eq '^path |fish_add_path' <<<"$T_OUT"
rm "$S/apt-get"
check "no apt-get -> 1" 1 5 doc "$L:$S"
expect "package names without apt-get" "fix     install (Debian package names): coreutils sed jq pandoc"

# optional tools only: want lines, an install line, then the ok line; exit 0
stub "$S" Linux; fake "$S" apt-get 'exit 0'; rm "$S/shellcheck" "$S/pdfinfo"
check "optional missing -> 0" 0 5 doc "$L:$S"
expect "want poppler" "want    pdfinfo (agt-fetch: PDF text and title)"
expect "want shellcheck" "want    shellcheck (tests/run-tests.sh)"
expect "install line for optional" "fix     sudo apt-get install poppler-utils shellcheck"
expect "required ok" "ok      required prerequisites found (bash $BV)"

# bash: the version of the bash first in PATH, not of the one running agt-doctor
for v in '3 2 3.2.57' '4 3 4.3.48'; do
  stub "$S" Linux; rm "$S/bash"; fake "$S" bash "echo '$v'"
  check "bash ${v##* } first in PATH -> 1" 1 5 doc "$L:$S"
  expect "bash ${v##* } named" "need    bash 4.4+ first in PATH (found ${v##* } at $S/bash)"
done
stub "$S" Linux; rm "$S/bash"; fake "$S" bash "echo '4 4 4.4.23'"
check "bash 4.4 -> 0" 0 5 doc "$L:$S"
expect "bash 4.4 ok" "ok      all prerequisites found (bash 4.4.23)"
rm "$S/bash"
check "no bash in PATH -> 1" 1 5 doc "$L:$S"
expect "no bash named" "need    bash 4.4+ first in PATH (no bash in PATH)"

# macOS with Homebrew (brew in PATH at H/bin): stock bash and BSD tools first
H=$d/hb; S=$H/bin; stub "$S" Darwin; fake "$S" brew 'exit 0'
rm "$S/bash" "$S/timeout" "$S/flock" "$S/pandoc"; fake "$S" bash "echo '3 2 3.2.57'"
for t in readlink stat date mv find xargs sed; do fake "$S" "$t" 'exit 1'; done
check "macOS stock tools first -> 1" 1 5 doc "$S"
expect "old bash" "need    bash 4.4+ first in PATH (found 3.2.57 at $S/bash)"
expect "BSD coreutils" "need    GNU coreutils first in PATH (not GNU: readlink stat date mv; missing: timeout)"
expect "BSD findutils" "need    GNU findutils first in PATH (not GNU: find xargs)"
expect "brew formula names" "fix     brew install bash coreutils findutils gnu-sed flock pandoc"
G="$H/opt/coreutils/libexec/gnubin $H/opt/findutils/libexec/gnubin $H/opt/gnu-sed/libexec/gnubin"
expect "profile PATH line" "fix     sh/bash/zsh profile: export PATH=\"\$HOME/.local/bin:$H/bin:${G// /:}:\$PATH\""
expect "fish PATH line" "fix     fish, run once: fish_add_path -m ~/.local/bin $H/bin $G"
mkdir -p "$H/opt/bash" "$H/opt/coreutils" "$H/opt/findutils" "$H/opt/gnu-sed" "$H/opt/flock" "$H/opt/pandoc"
check "macOS, formulas installed but not first in PATH -> 1" 1 5 doc "$S"
expect "still the PATH line" "fish_add_path -m ~/.local/bin $H/bin $G"
check "installed formulas: no brew install line" 1 1 grep -q 'brew install' <<<"$T_OUT"

# found through a chain of symlinks (as from ~/.local/bin), relative and absolute
mkdir -p "$d/l1" "$d/l2"; ln -s "$D" "$d/l2/agt-doctor"; ln -s ../l2/agt-doctor "$d/l1/agt-doctor"
check "through symlinks: -h -> 0" 0 5 "$d/l1/agt-doctor" -h
expect "through symlinks: help" "usage: agt-doctor"

# install.sh: report first, links made anyway, exit status unchanged; none with --uninstall
R=$d/few/bin; mkdir -p "$R"; ln -s "$BASH" "$R/bash"; fake "$R" uname 'echo Linux'
real "$R" dirname readlink date mkdir ln mv rm
export HOME=$d/home2; mkdir -p "$HOME"
check "install.sh, prerequisites missing -> 0" 0 10 env PATH="$R" "$BASH" "$C/install.sh"
expect "install.sh: links made" "link    ~/.claude/CLAUDE.md -> claude/CLAUDE.md"
expect "install.sh: warning at the end" "warning: prerequisites missing"
check "install.sh: report comes first" 0 1 test "$(first "$T_OUT")" = "need    GNU coreutils first in PATH (missing: stat timeout)"
check "install.sh: CLAUDE.md linked" 0 1 test -L "$HOME/.claude/CLAUDE.md"
check "install.sh --check: links ok -> 0 despite missing prerequisites" 0 10 env PATH="$R" "$BASH" "$C/install.sh" --check
expect "install.sh --check: still reports" "need    jq (agt-guard-bash hook"
check "install.sh --uninstall" 0 10 env PATH="$R" "$BASH" "$C/install.sh" --uninstall
check "install.sh --uninstall: no report" 1 1 grep -Eq '^(need|path|fix|warning:) ' <<<"$T_OUT"
S=$d/good/bin; stub "$S" Linux; real "$S" dirname readlink date mkdir ln mv rm
export HOME=$d/home3; mkdir -p "$HOME/.local/bin"
check "install.sh -n, all present -> 0" 0 10 env PATH="$HOME/.local/bin:$S" "$BASH" "$C/install.sh" -n
check "install.sh: ok line first" 0 1 test "$(first "$T_OUT")" = "ok      all prerequisites found (bash $BV)"
check "install.sh: no warning" 1 1 grep -q '^warning:' <<<"$T_OUT"

# /bin/bash 3.x with the stock PATH (macOS): install.sh -n and agt-doctor say what is wrong
v=$(/bin/bash -c 'echo "${BASH_VERSINFO[0]}"' 2>/dev/null) || v=''
if [ -n "$v" ] && [ "$v" -lt 4 ]; then
  export HOME=$d/home4; mkdir -p "$HOME"
  P=/usr/bin:/bin:/usr/sbin:/sbin
  check "/bin/bash $v: install.sh -n, stock PATH -> 0" 0 10 env -i HOME="$HOME" PATH="$P" /bin/bash "$C/install.sh" -n
  expect "/bin/bash $v: names the old bash" "need    bash 4.4+ first in PATH (found $v."
  expect "/bin/bash $v: names the BSD tools" "need    GNU coreutils first in PATH (not GNU: readlink"
  expect "/bin/bash $v: PATH fix" "fix     fish, run once: fish_add_path -m ~/.local/bin"
  expect "/bin/bash $v: dry run completes" "change(s) needed, nothing changed"
  expect "/bin/bash $v: warning" "warning: prerequisites missing"
  mkdir -p "$HOME/.local/bin"; ln -s "$C/bin/agt-doctor" "$HOME/.local/bin/agt-doctor"
  check "/bin/bash $v: agt-doctor via ~/.local/bin -> 1" 1 5 env -i HOME="$HOME" PATH="$HOME/.local/bin:$P" agt-doctor
  expect "/bin/bash $v: agt-doctor report" "need    GNU findutils first in PATH (not GNU: find xargs)"
  check "/bin/bash $v: ~/.local/bin on PATH: no path line" 1 1 grep -q '^path ' <<<"$T_OUT"
else echo "skip /bin/bash 3.x checks: /bin/bash is ${v:-absent}"; fi
t_done
