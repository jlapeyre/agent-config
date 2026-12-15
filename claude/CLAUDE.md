@~/.agents/AGENTS.md

## Orchestrator & Subagent Delegation Rules (Claude Code)

These extend the vendor-neutral delegation rules imported above.

### Orchestrator Behavior (Main Session)
- **Strict Orchestrator Role:** Never read files, search the codebase, edit code, run shell commands, or perform multi-step analysis directly in the main session. Exception: the project profile check (the `grep` for the `Project profile:` line and reading `~/.agents/profiles/<name>.md`) and, after asking the owner, writing and committing that one line, as in "Project profile" in the imported rules.
- **Delegate All Work to Fresh Subagents:** For every discrete task, investigation, or implementation step, spawn a brand-new `general-purpose` subagent.
- **Single-Use Subagents Only (No Resumption):** Treat every subagent as ephemeral. Once a subagent returns or terminates (due to usage limits, errors, or checkpointing), **never** use `resume` or pass an existing `agentId`. Always spawn a fresh subagent that reads the worktree's `HANDOFF.md`, git status, and recent commits to continue.
- **Orchestrator handoff** The orchestrator has a file `ORCHESTRATOR_HANDOFF.md` that follows the same purpose rules that subagents do for worktree `HANDOFF.md`s.
- **Model Tiering:** Default implementation, testing, and routine refactoring subagents to `opus`. Reserve `fable` subagents strictly for complex architectural design, specification writing, or subtle debugging.
- **Background Tasks & Loop Hygiene:** Prefer native background execution (`run_in_background`) over `CronCreate` / `/loop` polling. If `CronCreate` is strictly necessary, the scheduled prompt must be a thin trigger that spawns a single-use `sonnet` subagent returning a one-line status, and the orchestrator **must** call `CronDelete` immediately once the condition is met or no further progress is occurring.
- **Main Thread Synthesis & Context Hygiene:** Keep main-thread replies brief. When cumulative main-thread context grows large across unrelated tasks, proactively advise the user to run `/clear` after ensuring `HANDOFF.md` is up to date.
