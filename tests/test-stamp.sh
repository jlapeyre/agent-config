#!/usr/bin/env bash
# Tests for agt-stamp. A stub date, first in PATH, prints $FAKE_NOW, so every test has a fixed
# time (CI runs in UTC, and a real clock can cross midnight between two stamps).
# shellcheck disable=SC2016  # $1 etc. in single quotes are for bash -c or the stub
# shellcheck source=lib.sh
. "$(dirname -- "$0")/lib.sh"
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
mkdir "$d/stub"
printf '#!/bin/sh\necho "$FAKE_NOW"\n' >"$d/stub/date"; chmod +x "$d/stub/date"
export PATH="$d/stub:$PATH"
unset AGT_MODEL
at() { export FAKE_NOW=$1; }                         # the time the stub date prints
st() { printf '<!-- edited %s %s -->' "$1" "$2"; }   # stamp line for TIME MODEL
line() { sed -n "$1p" -- "$2"; }                     # line N of FILE
nst() { grep -c '^<!-- edited ' -- "$1"; }           # number of stamp lines in FILE
body() { tail -n +"$1" -- "$2" | cmp -s - "$3"; }    # FILE from line N on is the same as ORIG

f=$d/a.md
printf '# Title\n\nSome text.\n' >"$f"; cp "$f" "$d/a.orig"
at 2026-12-14T21:45-05:00
check "new stamp" 0 2 agt-stamp -m m1 "$f"
expect "says add" "add    $f"
check "stamp on line 1" 0 1 test "$(line 1 "$f")" = "$(st 2026-12-14T21:45-05:00 m1)"
check "rest unchanged" 0 1 body 2 "$f" "$d/a.orig"
at 2026-12-15T09:00-05:00
check "later day" 0 2 agt-stamp -m m1 "$f"
check "later day: new stamp on top" 0 1 test "$(line 1 "$f")" = "$(st 2026-12-15T09:00-05:00 m1)"
check "later day: old stamp below" 0 1 test "$(line 2 "$f")" = "$(st 2026-12-14T21:45-05:00 m1)"
at 2026-12-15T10:30-05:00
check "same day, same model" 0 2 agt-stamp -m m1 "$f"
expect "says update" "update $f"
check "same day, same model: replaced, 2 stamps" 0 1 test "$(nst "$f")" = 2
check "same day, same model: time updated" 0 1 test "$(line 1 "$f")" = "$(st 2026-12-15T10:30-05:00 m1)"
at 2026-12-15T11:00-05:00
check "same day, other model (AGT_MODEL)" 0 2 env AGT_MODEL=m2 agt-stamp "$f"
check "same day, other model: added, 3 stamps" 0 1 test "$(nst "$f")" = 3
check "same day, other model: on top" 0 1 test "$(line 1 "$f")" = "$(st 2026-12-15T11:00-05:00 m2)"
at 2026-12-15T11:30-05:00
check "-m wins over AGT_MODEL" 0 2 env AGT_MODEL=m2 agt-stamp -m m1 "$f"
check "only the newest stamp is replaced: 4 stamps" 0 1 test "$(nst "$f")" = 4
check "m1 on top" 0 1 test "$(line 1 "$f")" = "$(st 2026-12-15T11:30-05:00 m1)"
check "rest still unchanged" 0 1 body 5 "$f" "$d/a.orig"

# cap: at most 10, the oldest dropped
g=$d/cap.md; echo body >"$g"
for i in 01 02 03 04 05 06 07 08 09 10 11 12; do
  at "2026-11-${i}T08:00+00:00"; agt-stamp -m m1 "$g" >/dev/null
done
check "cap: 10 stamps" 0 1 test "$(nst "$g")" = 10
check "cap: newest on top" 0 1 test "$(line 1 "$g")" = "$(st 2026-11-12T08:00+00:00 m1)"
check "cap: oldest kept is the 3rd" 0 1 test "$(line 10 "$g")" = "$(st 2026-11-03T08:00+00:00 m1)"
check "cap: body after the stamps" 0 1 test "$(line 11 "$g")" = body
h=$d/many.md
{ for i in 12 11 10 09 08 07 06 05 04 03 02 01; do st "2026-10-${i}T08:00+00:00" m1; echo; done
  echo body; } >"$h"
at 2026-10-13T08:00+00:00
check "12 stamps already" 0 2 agt-stamp -m m1 "$h"
check "12 stamps already: trimmed to 10" 0 1 test "$(nst "$h")" = 10
check "12 stamps already: oldest kept is the 4th" 0 1 test "$(line 10 "$h")" = "$(st 2026-10-04T08:00+00:00 m1)"

# front matter
fm=$d/fm.md; printf -- '---\ntitle: T\n---\n# T\n' >"$fm"; head -n 3 "$fm" >"$d/fm.head"
at 2026-12-14T08:00-05:00
check "front matter" 0 2 agt-stamp -m m1 "$fm"
check "front matter: stamp right after it" 0 1 test "$(line 4 "$fm")" = "$(st 2026-12-14T08:00-05:00 m1)"
check "front matter: unchanged" 0 1 bash -c 'head -n 3 "$1" | cmp -s - "$2"' _ "$fm" "$d/fm.head"
at 2026-12-16T08:00-05:00
check "front matter, later day" 0 2 agt-stamp -m m1 "$fm"
check "front matter: newest first" 0 1 test "$(line 4 "$fm")" = "$(st 2026-12-16T08:00-05:00 m1)"
check "front matter: then the older stamp, then the text" 0 1 \
  test "$(line 5 "$fm")" = "$(st 2026-12-14T08:00-05:00 m1)" -a "$(line 6 "$fm")" = "# T"
printf -- '---\nno closing line\n' >"$d/hr.md"
check "--- without a closing --- is not front matter" 0 2 agt-stamp -m m1 "$d/hr.md"
check "stamp on line 1" 0 1 test "$(line 1 "$d/hr.md")" = "$(st 2026-12-16T08:00-05:00 m1)"

# other comments and stamp-like lines further down are not stamps
c=$d/c.md; printf '<!-- a note -->\n@AGENTS.md\n<!-- edited 2020-01-01T00:00+00:00 m1 -->\n' >"$c"
cp "$c" "$d/c.orig"
check "file starting with another comment" 0 2 agt-stamp -m m1 "$c"
check "the comment and the rest kept below the stamp" 0 1 body 2 "$c" "$d/c.orig"

# file shapes, mode, symlink
n=$d/nonl.md; printf '# T\nlast line' >"$n"; cp "$n" "$d/nonl.orig"
check "no trailing newline" 0 2 agt-stamp -m m1 "$n"
check "no trailing newline: body byte for byte" 0 1 body 2 "$n" "$d/nonl.orig"
e=$d/empty.md; : >"$e"
check "empty file" 0 2 agt-stamp -m m1 "$e"
check "empty file: the stamp line only" 0 1 bash -c 'printf "%s\n" "$1" | cmp -s - "$2"' _ \
  "$(st 2026-12-16T08:00-05:00 m1)" "$e"
m=$d/mode.md; echo x >"$m"; chmod 640 "$m"
check "mode 640" 0 2 agt-stamp -m m1 "$m"
check "mode kept" 0 1 test "$(stat -c %a -- "$m")" = 640
mkdir "$d/real"; echo body >"$d/real/t.md"; ln -s "$d/real/t.md" "$d/link.md"
check "through a symlink" 0 2 agt-stamp -m m1 "$d/link.md"
check "the link is still a link" 0 1 test -L "$d/link.md"
check "its target is stamped" 0 1 test "$(nst "$d/real/t.md")" = 1
check "no temp files left" 0 1 test -z "$(find "$d" -name '.agt-stamp.*')"

# errors
at 2026-12-17T08:00-05:00
check "no MODEL -> 2" 2 1 agt-stamp "$f"
expect "says how to give it" "give -m MODEL or set AGT_MODEL"
check "empty AGT_MODEL -> 2" 2 1 env AGT_MODEL= agt-stamp "$f"
check "MODEL with a space -> 2" 2 1 agt-stamp -m 'm 1' "$f"
check "MODEL with -- -> 2" 2 1 agt-stamp -m 'm--1' "$f"
check "no FILE -> 2" 2 1 agt-stamp -m m1
check "missing file -> 1" 1 2 agt-stamp -m m3 "$d/nope.md" "$f"
expect "names it" "$d/nope.md: no such file"
check "the other file is still stamped" 0 1 test "$(line 1 "$f")" = "$(st 2026-12-17T08:00-05:00 m3)"
check "directory -> 1" 1 1 agt-stamp -m m1 "$d/real"
expect "not a regular file" "$d/real: not a regular file"
at 'Mon Dec 14 08:00:00 EST 2026'
check "date not in -Iminutes form -> 1" 1 1 agt-stamp -m m1 "$f"
expect "says so" "not a time like"
t_done
