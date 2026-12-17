---
name: private-workspace
description: Set up and work inside an opt-in stealth private/ directory in a git repository, excluded via .git/info/exclude so neither its contents nor its existence ever appear in public history or tracked files.
---
<!-- edited 2026-12-17T01:15-05:00 gemini-4-neon -->

# Stealth Private Workspace (`private/`)

Use this only in repositories where local plans, research, or discussion must stay completely invisible to the public repository.

## Setup
Run `agt-init private [DIR]` in the repository's **main checkout** (pass `--git` only if the owner wants local git history inside `private/`):
- Adds `/private` and `/HANDOFF.md` to `.git/info/exclude` (never a tracked file like `.gitignore`).
- Warns if any tracked `.gitignore` already mentions `private` or `HANDOFF.md`.
- Creates `private/sources/` (with `index.tsv`), `private/notes/`, and `private/AGENTS.md`.

## Working Rules
- **Strict stealth:** Never `git add` or force-add anything under `private/` or `HANDOFF.md`. Never mention `private/` or its files in public commit messages, code, comments, documentation, or `.gitignore`. State technical decisions directly, not where they were discussed.
- **Startup check:** When `private/AGENTS.md` exists in the main checkout, read it before starting work. Search tools that respect git ignore rules skip `private/`; read its files by explicit path.
- **Layout:** Save downloaded web pages/PDFs with `agt-fetch -d private/sources URL`, clone reference repos under `private/sources/repos/`, and keep plans/notes under `private/notes/`.
- **Worktrees:** If working in a linked git worktree, read `private/` from the main checkout by path rather than duplicating it.
- **Local git (only if `private/.git` exists):** Commit local work inside `private/`; never push and never add a remote unless the owner asks.
