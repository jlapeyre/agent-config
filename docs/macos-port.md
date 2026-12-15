# macOS port: cross-machine handoff

Tracked on branch `feature/macos` so it travels between machines (`HANDOFF.md`,
`ORCHESTRATOR_HANDOFF.md` and `private/` are gitignored and do not). Read this first on either
machine. Kept after the merge (owner: keep work docs); to be archived under the work-files
scheme (`private/todo.md` topic 5).

## Goal & Current Phase

Make the `agt` process helpers (`agt-ps`, `agt-pwait`, `agt-kill`, `lib/agt-proc.sh`) and their tests
work on macOS with one code path for both OSes (portable `ps`, no `uname` branches). Then merge
`feature/macos` into main with `--no-ff`. No release ceremony (owner, 2026-12-14: no VERSION
bump, CHANGELOG entry or tag). Phase: port steps 1-5 green on the Mac; CI now has a macOS job;
Linux and macOS CI dispatched on `feature/macos` (the repo is public, so macOS runners are free).

## Mac setup

1. git (Xcode Command Line Tools: `xcode-select --install`) and Homebrew.
2. `brew install bash coreutils findutils gnu-sed flock pandoc jq shellcheck`. Optional: `poppler`
   (PDF checks in test-fetch.sh), `fish` (one test in test-pwait.sh).
3. PATH, e.g. in `~/.zprofile` (adapt for fish). `~/.local/bin` (where install.sh links `agt*`) is
   not on PATH by default, and without Homebrew bash first `#!/usr/bin/env bash` runs `/bin/bash`
   3.2 (`mapfile`, `${x,,}` fail there).

       eval "$(/opt/homebrew/bin/brew shellenv)"    # Intel Macs: /usr/local/bin/brew
       b=$(brew --prefix)
       export PATH="$HOME/.local/bin:$b/opt/coreutils/libexec/gnubin:$b/opt/findutils/libexec/gnubin:$b/opt/gnu-sed/libexec/gnubin:$PATH"

   Start Claude Code from such a shell: hooks inherit its PATH; `agt-guard-bash` needs `jq`.
4. `bash tests/run-tests.sh` needs no install: the tests put the checkout's `bin/` first in PATH.
5. Install (not done on the Mac: its `~/.local/bin/agt*` are an older pre-port copy, 0.2.0).
   WARNING: `install.sh` symlinks this checkout into `$HOME` (list: `links.txt`), backing up real
   files under `~/.local/state/agent-config/backup/`. Run `./install.sh -n` first. Whatever is
   checked out is then live. Register the hooks by hand in `~/.claude/settings.json` (README).

## Completed & Verified

- main = 154f55a, pushed. Tags v0.1.0 to v0.3.0 on origin; v0.3.0 = 2fa6f8c. CI (Ubuntu only,
  `.github/workflows/test.yml`) green on 154f55a. It runs on pushes to main and on PRs; on this
  branch by hand: `gh workflow run test.yml --ref feature/macos` (the branch must be on origin).
- `feature/macos` (not pushed): 5 port commits, one per file, then this doc.
- Mac before the port: test-pwait.sh 8 failures, test-kill.sh hung, test-git-state.sh 2.
- Mac after (macOS 26.7 arm64, bash 5.3, BSD `ps`/`pgrep`, gnubin first): shellcheck 0.12.0
  clean; `tests/run-tests.sh` ALL PASS in 60 s; no leftover test processes.

| File              | Pass | Fail | Skipped                                       |
|-------------------|------|------|-----------------------------------------------|
| test-fetch.sh     |  121 |    0 | PDF text and title checks (no poppler)        |
| test-git-state.sh |   17 |    0 |                                               |
| test-guard.sh     |   41 |    0 |                                               |
| test-help.sh      |   88 |    0 |                                               |
| test-install.sh   |  108 |    0 |                                               |
| test-kill.sh      |   17 |    0 |                                               |
| test-pwait.sh     |   22 |    0 | naive `while pgrep -f` loop (pgrep probe, n3) |
| test-run.sh       |   23 |    0 |                                               |
| test-until.sh     |   17 |    0 |                                               |
| test-ws.sh        |   76 |    0 |                                               |

- Against the pre-port code the strengthened checks fail without hanging: test-kill.sh 8
  failures in 3 s (6 with the new lib and old agt-kill), test-pwait.sh "returned after 0s".

## Port record

| Where                     | Was (Linux-only)                        | Now (procps and BSD ps)                         |
|---------------------------|-----------------------------------------|-------------------------------------------------|
| lib/agt-proc.sh:10-12     | (none)                                  | `agt_exists`: `ps -p PID -o pid= 2>/dev/null`   |
| lib/agt-proc.sh:14-20     | `agt_ppid_of`: /proc/PID/stat           | `ps -o ppid= -p PID`, trimmed; rc 1 if empty    |
| lib/agt-proc.sh:22-28     | `agt_state_of`: /proc/PID/stat          | `ps -o stat= -p PID`, trimmed, first char       |
| lib/agt-proc.sh:52        | `agt_candidates p`: `[ -d /proc/PID ]`  | `agt_exists` (note 1)                           |
| lib/agt-proc.sh:53-54     | `pgrep -x`, `pgrep -f`                  | kept (notes 3, 4)                               |
| lib/agt-proc.sh:72-73     | /proc/PID/cmdline; `[comm]` from stat   | `ps -ww -o args=`; `[$(ps -o comm=)]` (note 5)  |
| bin/agt-kill:62           | `ps -eo pid=,ppid=`                     | `ps -A -o pid=,ppid=` (note 5)                  |
| bin/agt-kill:68           | `[ ! -d /proc/$r ]` -> "not running"    | `agt_exists`                                    |
| bin/agt-kill:79-80        | `live`: `agt_state_of` per target       | one `ps -o pid=,stat= -p A,B,...` + awk         |
| tests/test-kill.sh:9-25   | /proc/PID/status; `wait` could hang     | stat empty or Z; "terminated"; kill -9 first    |
| tests/test-pwait.sh:8-16  | naive loop must time out (124)          | only if a pgrep probe matches its parent (n3)   |
| tests/test-pwait.sh:25-29 | "waits for a real job" passed in 0 s    | also requires >= 2 s elapsed                    |
| tests/test-pwait.sh:47-48 | `pgrep -P`, `ps --ppid` (procps only)   | `ps -A -o pid=,ppid=,stat=` + awk (note 6)      |
| tests/test-git-state.sh:6 | logical `mktemp -d` path (`/var/...`)   | `pwd -P`: git prints `/private/var/...`         |

Linux-unverified: lib/agt-proc.sh:11, 16, 24, 72-73; bin/agt-kill:62, 80 (comma-separated `-p`
list); tests/test-kill.sh:14; tests/test-pwait.sh:11 (probe must print `y`, so the 124 check
runs), 25-29, 48; tests/test-git-state.sh:6. `pgrep -P` on a live child (test-kill.sh:9) is
portable. `hooks/agt-guard-bash` (not changed) must stay bash 3.2-safe (`test-guard.sh:58`).

GNU-only, fine with the gnubin dirs first in PATH (no change; grep for them): `readlink -f`,
`timeout -k`, `stat -c`, `sha256sum`, `date -Iseconds`, `mv -fT`, `find -printf`, `xargs -0r`.
Bash 4+: `mapfile` (`agt-kill:51`), `${x,,}` (`agt-fetch`). The awk scripts are POSIX.

Notes (macOS verified; Linux side unverified):

1. Existence: `ps -p PID -o pid= 2>/dev/null` non-empty, not `kill -0` (EPERM on other users'
   PIDs; `test-pwait.sh` needs PID 1 alive). The `2>/dev/null` is needed: BSD ps prints
   `process id too large` for PIDs over 99999 (rc 1), and one such PID in a `-p A,B` list
   empties the whole output. `live` lists only PIDs taken from ps output.
2. Cost: each `ps` is a fork+exec (2.5 ms on the Mac); /proc reads forked nothing. One
   `agt_alive` candidate is about 16 calls (40 ms). Later (default: after 0.3.1): one
   `ps -A -o pid=,ppid=,stat=` snapshot per poll (13 ms for 961 processes) into associative arrays.
3. Ancestors: BSD pgrep excludes itself and all its ancestors, PID 1 included (`-a` keeps them);
   procps pgrep excludes only itself. `agt_alive` drops ancestors on both. So macOS `-x`/`-f`
   never return PID 1 (`launchd`), Linux `agt-ps -x systemd` can; `-p 1` works on both. The naive
   `while pgrep -f` loop ends at once on macOS: test-pwait.sh probes pgrep and skips it there.
   The guard hook keeps denying that loop on both OSes (one rule).
4. `pgrep -x`: Linux matches the kernel comm (file name, 15 chars). macOS matches the basename of
   argv[0] at full length, not p_comm (a 33-char `exec -a` name matched, its 16-char prefix did
   not). A script `./build.sh` is `build.sh` on Linux but `bash` on macOS: use `-f`. The
   `zz_xname` test agrees on both (file name and argv[0] basename are the same).
5. `ps`: macOS `-o comm=` prints argv[0] with its full path (`/sbin/launchd`), Linux the 15-char
   comm; the lib uses comm only in the cmdline fallback. BSD `-e` means "show environment" under
   `COMMAND_MODE=legacy` (`ps -eo` then listed 37 of 961 processes): use `-A`. `--ppid` is
   procps-only. BSD pads `ppid=` and `stat=` with spaces: trim them.
6. Zombies: BSD pgrep never lists them, even with `-P` or `-a`. Stat starts with Z on both; macOS
   args are `<defunct>`. Find them with `ps -A -o pid=,ppid=,stat= | awk`.

## Next Step

1. Linux: push `feature/macos` (owner's OK) and `gh workflow run test.yml --ref feature/macos`,
   or pull on Linux and `bash tests/run-tests.sh`. Map failures to the Linux-unverified list.
2. Owner decisions, defaults in brackets: snapshot speed-up (note 2) [after 0.3.1]; `-x`
   differences (note 4) in the `-x` help text and README [yes]; README macOS PATH notes and drop
   "(not yet tested)" [yes, at merge].
3. Done: `git merge --no-ff feature/macos` into main when both CI jobs are green, push main
   (owner OK, 2026-12-14). No VERSION, CHANGELOG or tag. Keep this doc.

## Open Questions

1. PID reuse: no start-time guard exists (the lib reads only ppid, state, cmdline, comm), so the
   port loses nothing. If wanted: `ps -o lstart= -p PID` exists on both, but its text differs by
   OS and locale; compare it only as an opaque string.
2. macOS CI: decided. The repo is public, so macOS runners are free; `test.yml` has a macOS
   job. The Linux job sets `AGT_TEST_REQUIRE_SELFMATCH=1` (naive-loop test must run, not skip).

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
  `agt-pwait` (on the Mac, the checkout's `bin/agt-pwait` until it is installed).
- Keep this doc after the merge; it gets archived with the other work docs (todo topic 5).
