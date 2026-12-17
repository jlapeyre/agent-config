---
name: research-workspace
description: Initialize and maintain a local research folder (sources/ + notes/) so primary web/PDF sources, cloned reference repos, and supporting excerpts survive /clear and remain readable across agent tools.
---
<!-- edited 2026-12-17T01:15-05:00 gemini-4-neon -->

# Research Workspace

Use this layout when doing multi-step research, literature/codebase surveys, or writing a long-lived report that will be iterated on across sessions.

## Setup
Run `agt-init research [DIR]` (defaults to current directory). It creates without overwriting:
- `sources/` (with `sources/index.tsv`) — primary inputs.
- `notes/` (with `notes/findings.md`) — supporting excerpts and cut material.

## Working Rules
- **Save primary sources:** Fetch web pages and PDFs you rely on with `agt-fetch URL` (writes `sources/<name>.md` and indexes it in `sources/index.tsv`), then read the saved file instead of citing summarized `WebFetch` output. Check `agt-fetch` warnings (short pages, login/bot walls) before trusting a saved file.
- **Clone reference repos locally:** Clone any external repositories you inspect into `sources/repos/` (never `/tmp`), and add `sources/repos/` to `.gitignore` if the research folder is under git.
- **Keep evidence in `notes/`:** Record key excerpts, source file references, and material deliberately omitted from the main report in `notes/findings.md` (or topic files under `notes/`). This lets a fresh session after `/clear` answer deep follow-up questions without re-fetching.
- **Keep deliverables at the top level:** Write the main report or design document at the top of the folder (e.g., `report.md`) in plain, self-contained English, and run `agt-stamp -m <model-id>` when done.
- **Never delete saved sources or notes** without asking the owner.
