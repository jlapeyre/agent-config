# agent-config: configuration for coding agents, installed by symlinks

This repo (`agent-config`, formerly named `agt`) holds my user-level configuration for coding
agents: global instructions, Claude Code subagents and rules, a Claude Code hook, and `agt`, a set
of shell helpers for agents. Files live here under git and `install.sh` symlinks them into `$HOME`,
so editing a file in the checkout changes the live configuration.

Instructions are split so that other agents can share them: `shared/AGENTS.md` is vendor-neutral,
and `claude/CLAUDE.md` imports it (its first line is `@~/.agents/AGENTS.md`, Claude Code's memory
import syntax) and adds only Claude Code material. Only Claude Code is wired up so far; Codex and
Gemini come later (they can read `~/.agents/AGENTS.md` through their own links).

## Layout

    shared/AGENTS.md         vendor-neutral global instructions
    shared/skills/           skills, one link per skill (none yet)
    claude/CLAUDE.md         imports ~/.agents/AGENTS.md, then Claude Code-only instructions
    claude/agents/           Claude Code subagents (deep-worker.md)
    claude/rules/            path-scoped Claude Code rules (julia.md: *.jl, Project.toml, Manifest.toml)
    hooks/agt-guard-bash     Claude Code PreToolUse hook (see below)
    bin/agt*                 agt shell helpers
    lib/                     bash code shared by bin/
    tests/                   tests/run-tests.sh: shellcheck and all tests
    links.txt                install manifest: what is linked where
    install.sh               installer

## What is managed and what is not

Managed (symlinks made by `install.sh`, from `links.txt`):

| Link in `$HOME`                  | Points to              | Kind                             |
|----------------------------------|------------------------|----------------------------------|
| `~/.agents/AGENTS.md`            | `shared/AGENTS.md`     | file                             |
| `~/.claude/CLAUDE.md`            | `claude/CLAUDE.md`     | file                             |
| `~/.claude/agents`               | `claude/agents`        | whole directory                  |
| `~/.claude/rules`                | `claude/rules`         | whole directory                  |
| `~/.claude/hooks/agt-guard-bash` | `hooks/agt-guard-bash` | file                             |
| `~/.local/bin/<name>`            | `bin/*`                | one link per file                |
| `~/.claude/skills/<name>`        | `shared/skills/*`      | one link per skill (none yet)    |

Not managed:

- `~/.claude/settings.json`. It mixes my choices with state Claude Code writes itself (permissions
  granted during sessions, model, plugins, feature flags), so under git it would churn, and a tool
  that rewrites it can replace a symlink with a plain file. The hook is registered there by hand
  (see below).
- All other Claude Code runtime state: `~/.claude.json`, `~/.claude/.credentials.json`, and
  `projects/`, `sessions/`, `history.jsonl`, `file-history/`, `plugins/`, `cache/`, ... under
  `~/.claude`. It is machine-specific, private (transcripts, credentials), or rewritten all the time.
- `~/.claude/skills` as a whole: it also holds skills synced from claude.ai, so only one link per
  skill of ours is made inside it.
- `~/.codex`, `~/.gemini`: not yet.

## Install, check, uninstall

    ./install.sh -n             # dry run: print what would change, change nothing
    ./install.sh                # make the links (idempotent; safe to re-run)
    ./install.sh --check        # report only; exit 1 if any link is missing, wrong or broken
    ./install.sh --uninstall    # remove links that point into this repo; add -n for a dry run

It prints one line per link:

| Word     | Meaning                                                                          |
|----------|----------------------------------------------------------------------------------|
| `ok`     | already a link to the right file                                                 |
| `link`   | link created (parent directories made as needed)                                 |
| `relink` | was a symlink elsewhere, or dangling; replaced (old target shown)                |
| `backup` | a real file or directory was there: moved to the backup dir, then linked         |
| `prune`  | dangling link into this repo in a glob destination dir (source removed): deleted |
| `skip`   | glob source with no match (e.g. `shared/skills/*` while it is empty)             |
| `unlink` | `--uninstall`: link into this repo removed                                       |
| `keep`   | `--uninstall`: real file, or link not into this repo, left alone                 |

It never deletes a real file or directory. Backups go to
`${XDG_STATE_HOME:-~/.local/state}/agent-config/backup/<YYYYmmdd-HHMMSS>/<path under ~>` and are not
restored by `--uninstall` (it prints where they are). Links are absolute paths to the checkout, so
after moving the checkout run `./install.sh` again to relink. When it creates the hook link it
reminds you that `settings.json` must name `$HOME/.claude/hooks/agt-guard-bash`.

`links.txt` format: one `<repo-relative source>  <destination>` per line; blank lines and `#`
comments are ignored. A leading `~` in the destination is `$HOME`. A source containing `*` links each
match as `<destination>/<basename>` (the destination is a directory); otherwise the destination is
the link path itself.

## `agt`: shell helpers for coding agents

Small bash scripts (`agt-*`) that replace hand-rolled shell loops that agents tend to get wrong
(never-ending `while pgrep -f` loops, uncapped output, `pkill -f node`, ...). They need only bash,
procps, coreutils, and git/curl for some tools. They work whatever shell calls them (fish, zsh, bash)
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

`agt-run` redaction masks the value of `NAME=value` when NAME contains TOKEN, SECRET, KEY, PASS, AUTH,
COOKIE or CREDENTIAL, and any literal occurrence of the value of such an environment variable (6+ chars).
It is best-effort, not a security boundary.

### Why `agt-pwait` and not `while pgrep -f X`

`pgrep -f X` matches its own caller: the `bash -c '... X ...'` command line (and the script's own
argv) contain the pattern, so the loop never ends. `lib/agt-proc.sh` drops every candidate that is an
ancestor or descendant of the script. See `tests/test-pwait.sh` for the reproduction.

## Claude Code hook: `hooks/agt-guard-bash`

A PreToolUse hook on the Bash tool. It denies commands containing a `while`/`until` loop whose
condition or body uses `pgrep -f PAT` or `ps ... | grep PAT`, because those match their own command
line and never end. The deny message points to `agt-pwait`, `run_in_background`, `wait $pid`.

| Command                                        | Result |
|------------------------------------------------|--------|
| `while pgrep -f job; do sleep 5; done`         | deny   |
| `while ps aux \| grep job; do ...`             | deny   |
| `bash -c 'until pgrep -f job; do ...'`         | deny   |
| `pgrep -f '[j]ob'` (bracket trick), `pgrep -x` | allow  |
| `ps aux \| grep -v grep \| grep job`           | allow  |
| `kill -0 $pid` loops, one-off `pgrep -f`       | allow  |
| `echo "while pgrep -f x"`, commit messages     | allow  |

It fails open: bad JSON, missing `jq` or any internal error allows the command. `install.sh` links
it to a stable path, `~/.claude/hooks/agt-guard-bash`; register that path (not the checkout's) so
moving the checkout only needs `./install.sh` re-run, not `settings.json` edited (a missing hook
path silently turns the guard off). `settings.json` is not managed, so add by hand to
`~/.claude/settings.json`:

    "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [
      {"type": "command", "command": "$HOME/.claude/hooks/agt-guard-bash"}]}]}

Disable: remove that entry; or set `AGT_GUARD=off` in the environment; or for one command add
`# agt-guard: allow` to it. Tests: `tests/test-guard.sh`.

## Tests

    tests/run-tests.sh          # shellcheck + all tests/test-*.sh

`tests/test-install.sh` runs a copy of the repo against a temporary `$HOME`; it never touches yours.
