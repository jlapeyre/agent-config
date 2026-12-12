# Changelog

## 0.2.0
- hooks/agt-guard-bash: Claude Code PreToolUse hook denying self-matching `while|until pgrep -f` / `ps | grep` loops (fails open).
- tests/test-guard.sh; install.sh prints the hook path.

## 0.1.0
- agt (list/dispatch), agt-ps, agt-pwait, agt-until, agt-run, agt-kill, agt-git-state.
- Self-match-safe process lookup (ancestors and descendants excluded), with regression tests.
