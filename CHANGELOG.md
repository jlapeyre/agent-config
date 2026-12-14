# Changelog

## 0.3.0 (unreleased)
- Repo grows from the `agt` toolkit into dotfiles for coding-agent configuration, installed by symlinks.
- New layout: `shared/AGENTS.md` (vendor-neutral global instructions), `claude/CLAUDE.md` (imports
  `@~/.agents/AGENTS.md`, then Claude Code-only rules), `claude/agents/deep-worker.md`,
  `claude/rules/julia.md` (path-scoped to `*.jl`, `Project.toml`, `Manifest.toml`). The text comes
  from the live `~/.claude/CLAUDE.md`, split with wording kept.
- `links.txt`: install manifest (`<repo-relative source> <destination>`; a glob source links each
  match into the destination directory).
- `install.sh` rewritten: driven by `links.txt`; links `~/.agents/AGENTS.md`, `~/.claude/{CLAUDE.md,
  agents,rules,hooks/agt-guard-bash}`, `~/.local/bin/agt*`. Reports ok/link/relink/backup/prune per
  link; moves real files and directories to `${XDG_STATE_HOME:-~/.local/state}/agent-config/backup/`
  before linking; never deletes real files. New options `-n/--dry-run`, `--check`, `--uninstall`.
- Changed: `install.sh` no longer takes a target-directory argument (bin links always go to
  `~/.local/bin`, as listed in `links.txt`); an argument is now a usage error.
- `settings.json` is still not managed; `install.sh` prints a reminder of the hook command
  `$HOME/.claude/hooks/agt-guard-bash` when it creates the hook link.
- tests/test-install.sh (runs against a temporary `$HOME`); run-tests.sh shellchecks install.sh.
- tests/test-pwait.sh no longer leaves a temp dir behind.
- shared/AGENTS.md: the `private/` rules file is `private/AGENTS.md` (`private/CLAUDE.md` also
  accepted); read whichever exist.
- README rewritten, shorter and most important first: install, layout, what is not managed, agt.
- New `agt-fetch`: save a web page, PDF or Word file as markdown in `./sources` with a url/date/
  sha256 header, indexed in `sources/index.tsv`; a URL or content already saved is not saved
  again; warns on short or login/bot-check pages. Needs pandoc, python3 and flock.
- New `agt-ws`: `init` a research workspace (`sources/`, `notes/`, `work/`, the rules in
  `AGENTS.md`, and a `CLAUDE.md` that imports them with `@AGENTS.md`; never overwrites a file) or
  show its `status` (sizes, disk, newest files, sources no note mentions).
- New hook `hooks/agt-log-web` (from `agt-hook-log`): PostToolUse, logs WebFetch/WebSearch calls
  to `sources/fetch-log.jsonl` in workspaces (where `sources/index.tsv` exists; `agt-ws init`
  creates it empty), ignoring other tools even without a matcher. `links.txt` links it to
  `~/.claude/hooks/agt-log-web`; register it by hand (README). `install.sh`'s reminder names both
  hooks.
- Every tool, `agt` and the hooks take `-h` and `--help`, with help that says what the tool
  does, options, examples and exit status. `agt -h` now prints help (tools and hooks); plain
  `agt` still lists the tools.
- Usage errors print the problem, the synopsis and `Try 'agt-X --help'` on stderr (exit 2), not
  the whole help. Now also usage errors: non-numeric `-t`, `-i`, `-g`, `-n`, `-w`, `-p`; extra
  arguments (`agt-ps -p 1 2`, `agt-git-state x`); PIDs together with `agt-kill -f`. Hooks exit 1
  on a bad argument, since 2 means "block" to Claude Code. Shared code in `lib/agt-cli.sh`.
- `agt-git-state`: the `private:` line names whichever of `README.md`, `AGENTS.md`, `CLAUDE.md`
  exist in `private/` (`AGENTS.md` was not reported).
- Tests: `test-help.sh` (every bin/ script and hook answers `-h`/`--help`, rejects an unknown
  option), `test-fetch.sh` (own server `tests/fetch-server.py`; skipped without pandoc), `test-ws.sh`
  (`agt-ws`, `agt-log-web`); one test runs `agt-ws init`, `agt-fetch` and `agt-log-web` together.
- Review fixes: `agt-until http` passes `[]` and `{}` in URLs through (curl `--globoff`);
  `agt-run` masking cannot loop forever, and a command that ignores the timeout's TERM gets KILL
  10 s later; whole-number options refuse leading zeros (bash reads `010` as octal); `agt-ws init`
  puts `work/` on a line of its own in `.gitignore`; `agt-ws status` counts a source as mentioned
  only by its whole name or URL; `agt-guard-bash` scans only the loop, not what follows it.
- `agt-fetch` hardening: the index is locked (parallel runs are safe), writes are atomic and
  checked, output names are safe and `-f` refetches, content is judged by its bytes as well as
  the Content-Type, URLs are literal (no curl globbing), redirects to non-http(s) are refused,
  `-m`/`-t` must be at least 1, and text inside a `<form>` is kept.
- CI: `.github/workflows/test.yml` runs shellcheck and `tests/run-tests.sh` on Ubuntu for pushes
  to main, pull requests, weekly and by hand.

## 0.2.1
- Repo renamed `agt` -> `agent-config` (the tool is still `agt`); README updated.
- README: register the hook via the stable path `$HOME/.claude/hooks/agt-guard-bash`, a symlink to
  the checkout's `hooks/agt-guard-bash`, so moving the repo does not break `settings.json`.
- install.sh prints that `ln -s` and the stable path (behavior unchanged).
- .gitignore: `ORCHESTRATOR_HANDOFF.md`.

## 0.2.0
- hooks/agt-guard-bash: Claude Code PreToolUse hook denying self-matching `while|until pgrep -f` / `ps | grep` loops (fails open).
- tests/test-guard.sh; install.sh prints the hook path.

## 0.1.0
- agt (list/dispatch), agt-ps, agt-pwait, agt-until, agt-run, agt-kill, agt-git-state.
- Self-match-safe process lookup (ancestors and descendants excluded), with regression tests.
