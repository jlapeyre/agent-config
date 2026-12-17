---
name: audit-agent-config
description: Audit local coding-agent configurations across Claude Code, Codex CLI, Gemini CLI/Antigravity, and a target repository for symlink drift, prompt accretion, mis-tiered rules, and stale hooks or scripts.
---
<!-- edited 2026-12-17T09:36-05:00 gemini-4-neon -->

# Audit Coding-Agent Configuration

Use this skill periodically (or when agent behavior starts feeling noisy or inconsistent) to verify that the installed configuration matches `agent-config`'s minimal, tiered design and has not accumulated ad-hoc accretion.

## Audit Checklist

1. **Symlink integrity (all three vendors):**
   - Run `./install.sh --check` in the `agent-config` checkout.
   - Verify expected links under `~/.agents/`, `~/.local/bin/`, `~/.claude/`, `~/.codex/`, `~/.gemini/`, and `~/.gemini/config/`, and flag dangling or unexpected links.
2. **Always-loaded context budget (accretion check):**
   - Check line counts and byte sizes of every unconditionally loaded file:
     - `shared/AGENTS.md` (target: <= 50 lines)
     - `claude/CLAUDE.md` (target: <= 15 lines)
     - If auditing a project repo: root `AGENTS.md` / `CLAUDE.md` / `GEMINI.md` and `private/AGENTS.md` or `private/CLAUDE.md` (flag any file over ~100–150 lines or ~8 KB for splitting/trimming).
3. **Rule tiering (right mechanism for each rule):**
   - Flag multi-step or occasional procedures that crept into always-loaded global files instead of `shared/skills/`.
   - Flag language/file-specific facts in global files that belong in path-scoped `claude/rules/` or a skill.
   - Flag hard invariants stated only as prose that should be a hook or `settings.json` option instead.
   - Check for contradictory or duplicated rules (e.g., conflicting date stamp formats, `/tmp` vs. `work/` rules, or leftover `plainenglish/` split rules).
4. **Vendor runtime hygiene (read-only inspection):**
   - In `~/.claude/settings.json` (if present): check that every registered hook path actually exists (no dead `agt-log-web` entry), and check whether `cleanupPeriodDays` is set as desired.
   - Check for stray or conflicting global instruction files across `~/.claude/`, `~/.codex/`, and `~/.gemini/` that are not managed by `links.txt`.

## Output Format
Produce a short, plain-English audit summary grouped into:
1. **Status** (passing checks vs. issues found).
2. **Concrete Findings** (each with exact file path, line count/size where relevant, and why it matters).
3. **Minimal Cleanup Plan** (small, concrete edits or removals—do not modify files outside the requested scope without asking).
