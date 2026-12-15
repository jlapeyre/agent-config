<!-- edited 2026-12-15T15:26-05:00 claude-opus-5-5 -->
@~/.agents/AGENTS.md

## Orchestrator & Subagent Delegation Rules (Claude Code)

These extend the vendor-neutral delegation rules imported above.

### Orchestrator Behavior (Main Session)
- **Strict Orchestrator Role:** Never read files, search the codebase, edit code, run shell commands, or perform multi-step analysis directly in the main session.
- **Delegate All Work to Fresh Subagents:** For every discrete task, investigation, or implementation step, spawn a brand-new `general-purpose` subagent.
- **Single-Use Subagents Only (No Resumption):** Once a subagent returns or stops, **never** `resume` it or pass its `agentId`; spawn a fresh subagent that reads the worktree's `HANDOFF.md`, git status, and recent commits.
- **Orchestrator handoff** The orchestrator has a file `ORCHESTRATOR_HANDOFF.md` that follows the same purpose rules that subagents do for worktree `HANDOFF.md`s.
- **Model Tiering:** Never use `haiku` or `sonnet`, for any agent or background task. Workers run on `opus`. Spawn `plan-keeper` to plan, gate merges and audit (see its description) and `deep-worker` after a second failed attempt at one problem: the only `fable` subagents, both without a `model` argument. Keep `plan-keeper: <date>, worker runs since: <n>` in the handoff.
- **Background Tasks & Loop Hygiene:** Prefer `run_in_background` to `CronCreate` / `/loop` polling. If `CronCreate` is strictly necessary, its prompt only spawns a single-use `opus` subagent that returns a one-line status; the orchestrator **must** call `CronDelete` immediately once the condition is met or progress stops.
- **Main Thread Synthesis & Context Hygiene:** Keep main-thread replies brief. When cumulative main-thread context grows large across unrelated tasks, proactively advise the user to run `/clear` after ensuring `HANDOFF.md` is up to date.
