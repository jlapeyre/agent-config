# macOS port: cross-machine handoff

Tracked on branch `feature/macos` so it travels between machines (`HANDOFF.md`,
`ORCHESTRATOR_HANDOFF.md` and `private/` are gitignored and do not). Read this first on either
machine. Delete it, or fold it into README/CHANGELOG, before the final merge to main.

## Goal & Current Phase

Make the `agt` process helpers (`agt-ps`, `agt-pwait`, `agt-kill`, `lib/agt-proc.sh`) and their tests
work on macOS with one code path for both OSes (portable `ps`, no `uname` branches). Then merge
`feature/macos` into main with `--no-ff` and release 0.3.1 (VERSION, CHANGELOG entry, tag).
Phase: nothing ported yet; the first run on a Mac is next.

## Mac setup

1. git (Xcode Command Line Tools: `xcode-select --install`) and Homebrew.
2. `brew install bash coreutils findutils gnu-sed flock pandoc jq`. Optional: `shellcheck` (lint),
   `poppler` (PDF checks in test-fetch.sh), `fish` (one test in test-pwait.sh).
3. PATH, e.g. in `~/.zprofile` (adapt for fish). Two gaps the README does not cover: `~/.local/bin`
   (where install.sh links `agt*`) is not on PATH by default on macOS, and without Homebrew bash
   first, `#!/usr/bin/env bash` runs `/bin/bash` 3.2 (`agt-kill` uses `mapfile`, `agt-fetch` uses
   `${x,,}`: both fail there).

       eval "$(/opt/homebrew/bin/brew shellenv)"    # Intel Macs: /usr/local/bin/brew
       b=$(brew --prefix)
       export PATH="$HOME/.local/bin:$b/opt/coreutils/libexec/gnubin:$b/opt/findutils/libexec/gnubin:$b/opt/gnu-sed/libexec/gnubin:$PATH"

   Check in a new shell: `bash --version` is 5.x; `readlink --version` and `stat --version` say GNU.
   Start Claude Code from such a shell: hooks inherit its PATH, and `agt-guard-bash` silently does
   nothing without `jq`.
4. Clone from origin (private GitHub repo), then `git switch feature/macos`.
5. `bash tests/run-tests.sh`. The tests put the checkout's `bin/` first in PATH, so no install is
   needed. Record the failures under Completed & Verified.
6. Install. WARNING: `install.sh` symlinks this checkout into `$HOME`: `~/.claude/CLAUDE.md`,
   `~/.claude/{agents,rules,hooks/*}`, `~/.agents/AGENTS.md`, `~/.local/bin/agt*` (full list:
   `links.txt`). Real files at those paths are moved to
   `~/.local/state/agent-config/backup/<timestamp>/`. So run `./install.sh -n` first and read it.
   After `./install.sh`, Claude Code's global instructions come from this repo (restart Claude Code
   to load them), and whatever is checked out in this clone is live: a half-ported
   `lib/agt-proc.sh` breaks the installed `agt-*` tools. Then `./install.sh --check`. Register the
   hooks by hand in `~/.claude/settings.json` (snippet in README).

## Completed & Verified

- main = 154f55a (README: requirements cover Linux and macOS, macOS "not yet tested"), pushed.
  Tags v0.1.0 to v0.3.0 on origin; v0.3.0 = 2fa6f8c.
- CI (Ubuntu only, `.github/workflows/test.yml`) is green on 154f55a (run 49375059994). It runs on
  pushes to main and on PRs, not on feature-branch pushes; to run it on this branch by hand:
  `gh workflow run test.yml --ref feature/macos`.
- `feature/macos` = main + this doc. Nothing has run on a Mac yet: the inventory below comes from
  reading the code on Linux.

## Port inventory

Linux-only, must change:

| Where                     | Now (Linux-only)                          | Portable replacement (procps and BSD ps)      |
|---------------------------|-------------------------------------------|-----------------------------------------------|
| lib/agt-proc.sh:12        | `agt_ppid_of`: ppid from /proc/PID/stat   | `ps -o ppid= -p PID`, trimmed; rc 1 if empty  |
| lib/agt-proc.sh:19        | `agt_state_of`: state from /proc/PID/stat | `ps -o stat= -p PID`, first char (Z = zombie) |
| lib/agt-proc.sh:46        | `agt_candidates p`: `[ -d /proc/PID ]`    | `ps -p PID -o pid=` (note 1)                  |
| lib/agt-proc.sh:47        | `pgrep -x NAME`                           | keep (note 3)                                 |
| lib/agt-proc.sh:48        | `pgrep -f REGEX`                          | keep (note 3)                                 |
| lib/agt-proc.sh:66        | `agt_cmdline`: /proc/PID/cmdline          | `ps -ww -o args= -p PID`                      |
| lib/agt-proc.sh:67        | fallback `[comm]` from /proc/PID/stat     | `ps -o comm= -p PID` (Linux kernel threads)   |
| lib/agt-proc.sh:2-3       | comments describe /proc                   | reword                                        |
| bin/agt-kill:68           | `[ ! -d /proc/$r ]` -> "not running"      | same existence test as :46 (note 1)           |
| bin/agt-kill:79-82        | `live`, `live_one` poll `agt_state_of`    | follows :19; cost (note 2)                    |
| tests/test-kill.sh:12     | child dead: /proc/PID/status State Z      | `ps -o stat= -p PID`: empty or starts with Z  |
| tests/test-pwait.sh:37    | `ps -o pid=,stat= --ppid PID` (procps)    | `ps -A -o pid=,ppid=,stat=` + awk (note 4)    |
| tests/test-pwait.sh:9-10  | naive `while pgrep -f` loop expects 124   | needs design (note 3)                         |
| tests/test-pwait.sh:25-29 | renamed copy of bash, `zz_xname`          | verify: copy runs, comm is zz_xname           |
| tests/test-pwait.sh:42    | PID 1 (other user) counts alive           | ok with `ps -p`; fails with `kill -0`         |

Already portable: `bin/agt-kill:62` `ps -eo pid=,ppid=` (on macOS `-e` = `-A`); `pgrep -P` in
`tests/test-kill.sh:9` and `tests/test-pwait.sh:36` (BSD pgrep has `-P`). `setsid` is not used.
`hooks/agt-guard-bash` needs no change, but must stay bash 3.2-safe: it may run under `/bin/bash`
when Claude Code's PATH lacks Homebrew bash, and `tests/test-guard.sh:58` runs it with `/bin/bash`.

GNU-only, fine with the gnubin dirs first in PATH (no change): `readlink -f` (every `bin/*`,
`install.sh:47`, `lib/agt-proc.sh:7`), `timeout -k` (`agt-run:79`; tests), `stat -c` (`agt-until:51,53`,
`agt-fetch:117`, `test-run.sh:29`), `sha256sum` (`agt-fetch:120`), `date -Iseconds` (`agt-fetch:77`),
`mv -fT` (`agt-fetch:260`), `find -printf` (`agt-ws:131`, `test-install.sh:19`), `xargs -0r`
(`agt-ws:141`). Bash 4+: `mapfile` (`agt-kill:51`), `${x,,}` (`agt-fetch:131-132`). The awk scripts
are POSIX (BSD awk is fine).

Notes:

1. Existence test: `ps -p PID -o pid= >/dev/null`, not `kill -0`. `kill -0` fails with EPERM on
   other users' processes, and `test-pwait.sh:42` requires PID 1 (root-owned) to count as alive.
   Put it in one helper (e.g. `agt_exists PID`) for `agt-proc.sh:46` and `agt-kill:68`.
2. Cost: `$(<"/proc/...")` reads need no fork; each `ps` call is one. `agt_is_ours` walks the
   parent chain of every candidate, and `agt-pwait`/`agt-kill` poll. Better: one
   `ps -A -o pid=,ppid=,stat=` snapshot per poll into bash associative arrays, then walk in
   memory (also one consistent view). One `ps` per lookup is fine as a first step if tests stay fast.
3. pgrep: BSD pgrep (macOS) by default excludes itself and all its ancestors (`-a` includes them;
   confirm with `man pgrep` on the Mac); Linux pgrep excludes only itself. `agt_alive` drops
   ancestors anyway, so the lib is unaffected. But `test-pwait.sh:9-10` (proves a naive
   `while pgrep -f` loop never ends, expects 124) probably ends at once on macOS and fails.
   `-x` compares the process name: Linux comm (15 chars), macOS p_comm (16).
4. Zombie child for `test-pwait.sh:37`:
   `ps -A -o pid=,ppid=,stat= | awk -v p="$zp" '$2 == p && $3 ~ /^Z/ { print $1 }'`

## Next Step

1. On the Mac: setup steps 1-5; record the test results in this doc. Expected failures: the
   `test-kill.sh` and `test-pwait.sh` checks that touch /proc, `ps --ppid` or the naive loop.
2. Port `lib/agt-proc.sh` per the inventory (helper `agt_exists`, `ps` for ppid, state and
   cmdline), then `agt-kill:68`, then the tests. Small commits; `bash tests/run-tests.sh` on the
   Mac after each.
3. Check Linux still passes: on Linux pull and run the tests, or
   `gh workflow run test.yml --ref feature/macos`.
4. Done: README (drop "not yet tested"; PATH notes if agreed), CHANGELOG 0.3.1, VERSION 0.3.1,
   delete this doc, `git merge --no-ff feature/macos` into main, tag v0.3.1. Push main and the tag
   only with the owner's OK.

## Open Questions

1. PID reuse: no start-time guard exists today (`lib/agt-proc.sh` reads only ppid, state,
   cmdline and comm), so the `ps` port loses nothing. If one is wanted: `ps -o lstart= -p PID`
   exists on both, but its text differs by OS and locale; compare it only as an opaque string.
2. pgrep (note 3): after confirming BSD's ancestor exclusion, skip `test-pwait.sh:9-10` on macOS,
   or expect the real macOS result there? Keep the guard hook's `while pgrep -f` deny on macOS
   (harmless, one rule for both OSes)?
3. macOS CI: the earlier decision is no macOS CI; fix problems reactively. Still right?
4. README: add the macOS PATH notes (`~/.local/bin`, Homebrew bash first, start Claude Code from
   that shell) and drop "(not yet tested)" once the tests pass on the Mac?

## Working rules

The owner's standing rules. After install they also load from `~/.agents/AGENTS.md`; on a fresh
Mac they do not, so follow them from here.

- Git: work on a feature branch (`feature/macos`), small commits with clear messages; at the end
  of a theme of work, `git merge --no-ff` into main with a good message.
- Never create repos or remotes, and never push, without the owner's explicit OK. Pushing
  `feature/macos` is how this doc syncs between machines: still ask first.
- Before every commit, scan the diff for personal data: home paths (`/home/<user>`,
  `/Users/<user>`), emails, tokens, keys. Write `~` or `$HOME` in docs.
- README style: direct, concise, most important first, no backstory at the top.
- Markdown tables: align the columns so they read well as plain text.
- Never commit `HANDOFF.md`, `ORCHESTRATOR_HANDOFF.md` or anything in `private/` (all gitignored).
- Session state on the Mac goes in a local, gitignored `ORCHESTRATOR_HANDOFF.md` / `HANDOFF.md`.
  The cross-machine record is this file: when stopping work, rewrite it in place (under ~150
  lines), commit, and push `feature/macos` (with OK) so the other machine can pull it.
- Never wait with `while pgrep -f X` or `ps | grep X` loops: use native background execution or
  `agt-pwait` (on macOS, only once it is ported).
- Before the final merge to main, delete this doc or fold it into README/CHANGELOG.
