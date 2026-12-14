# Changelog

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
