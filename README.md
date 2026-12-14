# agent-config: `agt` shell helpers for coding agents

This repo (`agent-config`, formerly named `agt`) holds `agt`: small bash scripts (`agt-*`) that
replace hand-rolled shell loops that agents tend to get wrong (never-ending `while pgrep -f` loops,
uncapped output, `pkill -f node`, ...). They need only bash, procps, coreutils, and git/curl for
some tools. They work whatever shell calls them (fish, zsh, bash)
and whatever agent (Claude Code, Codex, ...), since each has a `#!/usr/bin/env bash` shebang.

Run `agt` for the list; `agt-X -h` for usage; `agt X ...` is the same as `agt-X ...`.

| Command         | Purpose                                                                          |
|-----------------|----------------------------------------------------------------------------------|
| `agt-ps`        | is a process running? (`-p PID`, `-x NAME`, `-f REGEX`); prints `PID cmdline`    |
| `agt-pwait`     | wait until a process is gone; self-match safe; zombies count as gone             |
| `agt-until`     | wait for `port N`, `http URL`, `file P`, `log FILE REGEX`, or `cmd -- ...`       |
| `agt-run`       | run with timeout, capped/truncated, secret-redacted output; exit code kept       |
| `agt-kill`      | TERM a process tree, then KILL; never kills its own ancestors                    |
| `agt-git-state` | repo root, main checkout, branch, upstream, dirty counts, worktrees, `private/`  |

Exit codes: 0 ok, 1 condition false/failed, 2 usage, 124 timeout. Default timeouts are 540 s
(under the Bash tool's 600 s cap). For a process an agent started itself, the Bash tool's
`run_in_background` is still the best choice; use `agt-pwait` for processes started elsewhere
(or inside a backgrounded call for waits longer than 10 minutes).

## Why `agt-pwait` and not `while pgrep -f X`

`pgrep -f X` matches its own caller: the `bash -c '... X ...'` command line (and the script's own
argv) contain the pattern, so the loop never ends. `lib/agt-proc.sh` drops every candidate that is an
ancestor or descendant of the script. See `tests/test-pwait.sh` for the reproduction.

## Claude Code hook: `hooks/agt-guard-bash`

A PreToolUse hook on the Bash tool. It denies commands containing a `while`/`until` loop whose
condition or body uses `pgrep -f PAT` or `ps ... | grep PAT`, because those match their own command
line and never end. The deny message points to `agt-pwait`, `run_in_background`, `wait $pid`.

| Command                                       | Result |
|-----------------------------------------------|--------|
| `while pgrep -f job; do sleep 5; done`        | deny   |
| `while ps aux \| grep job; do ...`            | deny   |
| `bash -c 'until pgrep -f job; do ...'`        | deny   |
| `pgrep -f '[j]ob'` (bracket trick), `pgrep -x`| allow  |
| `ps aux \| grep -v grep \| grep job`          | allow  |
| `kill -0 $pid` loops, one-off `pgrep -f`      | allow  |
| `echo "while pgrep -f x"`, commit messages    | allow  |

It fails open: bad JSON, missing `jq` or any internal error allows the command. Register it
through a stable path, `~/.claude/hooks/agt-guard-bash`, that is a symlink to the repo checkout's
copy. Then moving or renaming the checkout only needs the link redone, not `settings.json` edited
(a missing hook path silently turns the guard off):

    mkdir -p ~/.claude/hooks
    ln -sfn /path/to/agent-config/hooks/agt-guard-bash ~/.claude/hooks/agt-guard-bash

and in `~/.claude/settings.json`:

    "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [
      {"type": "command", "command": "$HOME/.claude/hooks/agt-guard-bash"}]}]}

Disable: remove that entry; or set `AGT_GUARD=off` in the environment; or for one command add
`# agt-guard: allow` to it. Tests: `tests/test-guard.sh`.

## Install and test

    ./install.sh              # symlinks bin/agt* into ~/.local/bin
    tests/run-tests.sh        # shellcheck + all tests

`agt-run` redaction masks the value of `NAME=value` when NAME contains TOKEN, SECRET, KEY, PASS, AUTH,
COOKIE or CREDENTIAL, and any literal occurrence of the value of such an environment variable (6+ chars).
It is best-effort, not a security boundary.
