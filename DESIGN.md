<!-- edited 2026-12-17T10:20-05:00 gemini-4-neon -->
# Design and Architecture

This document records why `agent-config` is organized the way it is, what each tier and tool is responsible for, and where the boundaries sit—so future changes stay cohesive rather than accreting ad-hoc rules and scripts.

## 1. Core Principles

1. **Keep always-loaded context small.** Global instruction files are injected into every turn of every session. As they grow, compliance drops and token overhead rises. Target: `shared/AGENTS.md` <= 50 lines, `claude/CLAUDE.md` <= 15 lines.
2. **Use the right mechanism for each constraint.** Do not dump every procedure or invariant into global prose when the agent harness provides a better tier.
3. **One source of truth across three vendors.** Shared rules and skills live in `shared/` and are symlinked into Anthropic (Claude Code), OpenAI (Codex CLI), and Google (Gemini CLI & Antigravity) by one manifest-driven installer (`links.txt` + `install.sh`), without separate per-vendor scripts.
4. **Zero Homebrew / GNU-tool requirements.** All helpers and hooks use Python 3 standard library plus `git` and `curl` (pre-installed on stock Linux and stock macOS with Command Line Tools), with `pandoc` and `poppler` (`pdftotext`/`pdfinfo`) strictly optional.
5. **Persist primary inputs and living deliverables; let TUI logs keep process exhaust.**

## 2. Rule Tiering

| Tier                         | Files                                             | When Loaded                                                                 | Responsibility                                                                                                                                                                   |
|------------------------------|---------------------------------------------------|-----------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Global instructions**      | `shared/AGENTS.md`, `claude/CLAUDE.md`            | Every turn, every project                                                   | Short, universal habits: plain-English writing, question background, no pop-ups, table alignment, `agt-stamp`, git workflow, context-cost delegation, `agt-fetch` / `agt-pwait`. |
| **Path-scoped rules**        | `claude/rules/julia.md`                           | Only when touching matching files (`*.jl`, `Project.toml`, `Manifest.toml`) | Local environment facts that would waste tokens in unrelated repos.                                                                                                              |
| **On-demand skills**         | `shared/skills/*/SKILL.md`                        | Only name + short description in context; full body loaded when invoked     | Occasional multi-step workflows (`research-workspace`, `private-workspace`, `julia-env`, `audit-agent-config`).                                                                  |
| **Hooks & runtime settings** | `hooks/agt-guard-bash`, `~/.claude/settings.json` | Outside the prompt (zero token cost)                                        | Deterministic enforcement: blocking self-matching wait loops, retaining session transcripts (`cleanupPeriodDays: 365`), optional model restrictions.                             |

## 3. Persistence Model: Vendor Logs vs. Workspace Files

Coding-agent CLIs store full conversation and subagent transcripts on disk, but a fresh or `/clear`ed session starts with an empty context window, auto-memory is heavily size-capped for short preferences, `WebFetch` returns a summarizer's summary rather than the page itself, and `/tmp` artifacts disappear on reboot.

This repository separates durable workspace artifacts from process logs:

- **Saved in the workspace (`sources/` and `notes/`):** Primary web pages and PDFs (`agt-fetch` -> `sources/<name>.md` + `sources/index.tsv`), cloned reference repositories (`sources/repos/`), living reports/plans, and supporting excerpts/cut material (`notes/findings.md`). These survive `/clear`, reboots, and switching between Claude, Codex, and Gemini.
- **Left to vendor session logs:** Verbatim subagent prompts and intermediate subagent transcripts. Setting `"cleanupPeriodDays": 365` in `~/.claude/settings.json` keeps full logs on disk without duplicating them into `briefs/` or `agent-reports/` folders.
- **Opt-in stealth `private/`:** Repositories whose local planning, design discussion, or private tests must never appear in public git history, code, comments, documentation, or `.gitignore` use `agt-init private`, which excludes `/private` and `/HANDOFF.md` via `.git/info/exclude` and initializes `private/` as a standalone local git repository (no remote). Projects grow extra subfolders inside `private/` (`plans/`, `decisions/`, `reports/`, `archive/`, `scripts/`, or a project-local `justfile`) only as needed.

## 4. Repository File Tree

```text
agent-config/
  shared/
    AGENTS.md                           # <= 50 lines: universal rules for all three vendors
    skills/
      research-workspace/SKILL.md       # sources/ + notes/ workflow for research topics
      private-workspace/SKILL.md        # opt-in stealth private/ git workspace via .git/info/exclude
      julia-env/SKILL.md                # local Julia / jinstall facts (for Codex & Gemini)
      audit-agent-config/SKILL.md       # periodic drift, symlink, and accretion audit
  claude/
    CLAUDE.md                           # imports @~/.agents/AGENTS.md + brief Claude-only notes
    rules/
      julia.md                          # path-scoped Julia facts (auto-loaded in Claude Code)
  hooks/
    agt-guard-bash                      # Python 3 stdlib PreToolUse hook blocking while pgrep -f / ps|grep
  bin/
    agt                                 # lists and dispatches agt-* helpers
    agt-fetch                           # saves web pages/PDFs as markdown in sources/ + index.tsv
    agt-stamp                           # adds/updates <!-- edited TIMESTAMP MODEL --> atop prose markdown
    agt-pwait                           # self-match-safe process wait via portable ps
    agt-init                            # initializes research or stealth private/ workspaces
  links.txt                             # single symlink manifest for shared/, bin/, Claude, Codex, Gemini
  install.sh                            # bash 3.2-safe symlink installer (backup, check, uninstall, prune)
  tests/
    run_tests.py                        # portable stdlib Python unittest suite (Linux & macOS)
  .github/workflows/
    test.yml                            # Ubuntu (shellcheck + tests) and stock macOS (tests) CI
  README.md                             # quickstart, vendor link map, and manual settings snippets
  DESIGN.md                             # this document: architecture, scope, and rationale
  CHANGELOG.md, VERSION                 # historical release record
```

## 5. Exact Scope of Rules, Skills, and Tools

### Global rules (`shared/AGENTS.md`, 29 lines)
- **Communication & Plain English:** Direct, factual prose; full sentences, concrete names instead of bare codes (`C4`, `E7`), no commit-hash walls, terms defined on first use. Routine technical choices are made directly; non-trivial design questions are grouped together (in chat, at the top of a document, or in a dedicated short brief) with 1–2 paragraphs of background per question (current state, project fit, options, consequences).
- **Opening Files & Applications:** Never pop up files or apps unless explicitly asked; write the file and report its full path.
- **Markdown & Provenance:** Align markdown tables for plain-text readability; stamp finished prose markdown files via `agt-stamp -m <model-id>` so recency and authoring model are visible at a glance.
- **Git:** Small/personal repos or minor fixes commit straight to `main`; larger multi-step features or shared repos use feature branches with small commits and `--no-ff` merges (preserving both `--first-parent` overview history and granular detail). Individual repos can state their workflow in one line in `AGENTS.md` or `private/AGENTS.md`. No version bumps, tags, or releases unless asked.
- **Delegation & Context:** Draw the line by context cost—quick reads (1–5 files), short commands, small edits, and iterative document editing stay in the main session; broad scans, verbose build/test output, multi-file implementation, and parallel work go to subagents. Resume subagents for immediate follow-ups; start fresh when context grows large. Write `HANDOFF.md` only when pausing multi-day work or before `/clear`.
- **Research, Sources & Helpers:** No `/tmp` clones or downloads; save cited web/PDF sources with `agt-fetch` into `sources/` and keep evidence in `notes/`; never use `while pgrep -f` / `ps | grep` (use native background tasks or `agt-pwait`); use the workspace and audit skills as needed.

### Skills (`shared/skills/`)
- `research-workspace`: Setup (`agt-init research`) and evidence-retention conventions for deep, multi-session research.
- `private-workspace`: Setup (`agt-init private`, embedded local git repo by default, `--no-git` optional) and strict stealth rules for repos whose local notes must stay completely out of public history.
- `julia-env`: Local `jinstall` Julia versions, `--startup-file=no`, `julia-1.7` depot, and secret-safe error truncation for Codex and Gemini (mirroring path-scoped `claude/rules/julia.md`).
- `audit-agent-config`: Periodic check for symlink drift, always-loaded file bloat, mis-tiered rules, and dead hooks/settings across all three vendors and target repos.

### Tools (`bin/` and `hooks/`)
Only tools that address recurring, silent, or cross-session failure modes are kept:
- `agt`: Discovery and subcommand dispatcher (`agt <tool> ...`).
- `agt-fetch`: Solves `WebFetch` summarization loss; deduplicates by URL and SHA-256 under `fcntl.flock`; converts HTML via `pandoc` when installed or a built-in stdlib HTML-to-markdown parser when absent; handles PDFs, docx, UTF-8 text, and binaries; warns on short pages or bot/login walls.
- `agt-stamp`: Enforces one uniform provenance header (`<!-- edited YYYY-MM-DDTHH:MM±HH:MM MODEL -->`) preserving YAML front matter, file modes, and symlink targets, capping history at 10 lines.
- `agt-pwait` + `hooks/agt-guard-bash`: Hook deterministically blocks self-matching wait loops and directs agents to `agt-pwait`, which excludes itself, its ancestors, and its descendants via portable `ps`.
- `agt-init`: Idempotent initializer for `research` (`sources/` + `notes/`) and stealth `private` (`.git/info/exclude`, embedded local git repo by default, tracked-`.gitignore` leak warning, worktree refusal).

## 6. Three-Vendor Installation Without Per-Vendor Scripts

`links.txt` maps `shared/AGENTS.md` and `shared/skills/*` into `~/.agents/`, `~/.claude/`, `~/.codex/`, `~/.gemini/`, and `~/.gemini/config/` (Antigravity deduplicates rules by resolved symlink target, so linking both `~/.gemini/GEMINI.md` and `~/.gemini/config/AGENTS.md` covers Gemini CLI and Antigravity without double-loading). `install.sh` stays a single generic manifest linker with safe timestamped backups, automatic pruning of dangling links into this checkout, and a non-destructive JSON merge on `~/.claude/settings.json` (ensuring `cleanupPeriodDays >= 365`, registering `agt-guard-bash`, and pruning retired `agt-log-web` while preserving all other user keys).

## 7. Preventing Drift and Historical Recovery

- Run the `audit-agent-config` skill periodically (or when adding new rules) to verify link health, always-loaded line counts, and rule tiering.
- Earlier scripts retired during simplification (`agt-questions`, `agt-private`, `agt-ws`, `agt-doctor`, `agt-ps`, `agt-until`, `agt-kill`, `agt-run`, `agt-git-state`, `hooks/agt-log-web`, `claude/agents/{plan-keeper,deep-worker}.md`) are preserved in git history under tag `v0.3.0-pre-simplify`.
