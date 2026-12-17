<!-- edited 2026-12-17T01:15-05:00 gemini-4-neon -->
@~/.agents/AGENTS.md

## Claude Code Notes
- Prefer `run_in_background` over `/loop` or `CronCreate` polling. If a cron trigger is strictly needed, delete it immediately once the condition is met or progress stops.
- Keep main-thread replies brief; before `/clear` on active multi-step work, update `HANDOFF.md` if needed.
- Local runtime settings (`cleanupPeriodDays`, hooks, optional model restrictions) live in `~/.claude/settings.json` and are documented in `agent-config/README.md`.
