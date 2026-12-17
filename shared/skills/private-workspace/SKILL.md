---
name: private-workspace
description: Set up and work inside an opt-in stealth private/ git repository inside a checkout, excluded via .git/info/exclude so neither its contents nor its existence ever appear in public history or tracked files.
---
<!-- edited 2026-12-17T09:36-05:00 gemini-4-neon -->

# Stealth Private Workspace (`private/`)

Use this in repositories where local plans, design discussions, research, or private tests must stay completely invisible to the public repository.

## Setup
Run `agt-init private [DIR]` in the repository's **main checkout** (idempotent; pass `--no-git` only if local commit history inside `private/` is not wanted):
- Adds `/private` and `/HANDOFF.md` to `.git/info/exclude` (never a tracked file like `.gitignore`).
- Warns if any tracked `.gitignore` already mentions `private` or `HANDOFF.md`.
- Initializes `private/` as its own standalone local git repository (`private/.git`, no remote).
- Creates `private/sources/` (with `index.tsv`), `private/notes/`, `private/README.md`, `private/AGENTS.md`, and `private/.gitignore`.

## Working Rules
- **Strict stealth:** Never `git add` or force-add anything under `private/` or `HANDOFF.md` in the outer repo. Never mention `private/` or its files in public commit messages, code, comments, documentation, or `.gitignore`. State technical decisions directly, not where they were discussed.
- **Startup check:** When `private/README.md`, `private/AGENTS.md`, or `private/CLAUDE.md` exists in the main checkout, read it before exploring the codebase. Search tools that respect git ignore rules skip `private/`; read its files by explicit path.
- **Grow organically:** Start with `sources/` and `notes/`. Add project-specific folders inside `private/` (such as `plans/`, `decisions/`, `reports/`, `archive/`, `scripts/`, or a project-local `justfile`) only when that repository actually needs them.
- **Sources & notes:** Save downloaded web pages/PDFs with `agt-fetch -d private/sources URL`, clone reference repos under `private/sources/repos/`, and keep notes/drafts in `private/notes/`.
- **Worktrees:** If working in a linked git worktree, read `private/` from the main checkout by path rather than duplicating it.
- **Local commits only:** Commit finished work inside `private/` with explicit pathspecs (`git -C private commit -m ... -- <files>`); never push and never add a remote unless the owner asks.
