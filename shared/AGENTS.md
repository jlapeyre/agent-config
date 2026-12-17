<!-- edited 2026-12-17T09:36-05:00 gemini-4-neon -->
## Communication & Plain English
- Be direct and factual: state technical facts immediately without filler, dramatic contrast, or rhetorical transitions.
- Write plans, reports, and owner-facing notes in plain, self-contained English: full sentences, concrete file/concept names rather than bare codes (`C4`, `E7`), no long lists of commit hashes, and brief definitions of terms on first use.
- Decide routine technical choices yourself and mention them briefly. For non-trivial design questions for the owner, group the key questions together (in chat, at the top of a document, or in a short dedicated markdown brief) with 1–2 paragraphs of background per question—what is done now, how it fits the broader project, the concrete options, and their consequences—so the owner can decide without hunting through other files.

## Opening Files & Applications
- Never open, display, or pop up a file or application (`open`, `xdg-open`, `emacsclient`, `code`, browser, preview) unless explicitly asked. Write the file and report its full path.

## Markdown & Provenance
- Align columns in markdown tables so they are readable as plain text.
- When finished editing a prose markdown file (report, plan, README, rules—not changelogs, logs, generated files, or fetched sources), run `agt-stamp -m <model-id> FILE...` to record `<!-- edited YYYY-MM-DDTHH:MM±HH:MM <model-id> -->` at line 1 (or right after YAML front matter; newest first, max 10).

## Git
- For small/personal repos or minor fixes, commit directly on `main` with clear messages.
- For larger multi-step features or shared repos, use a branch with small commits and merge into `main` with `--no-ff` (preserving both high-level `--first-parent` history and granular detail). A repo's `AGENTS.md` or `private/AGENTS.md` may state its workflow in one line.
- Do not bump versions, tag, or make releases unless asked.

## Delegation & Context
- Draw the line by context cost: do quick reads (1–5 files), short commands, small edits, and iterative document editing directly in the main session.
- Delegate to subagents for broad codebase scans, verbose build/test output, multi-file implementation, or tasks that parallelize cleanly.
- Resume a subagent for immediate follow-ups on the same subtask; start a fresh subagent when its context grows large or the task changes.
- Write a short `HANDOFF.md` only when pausing mid-way through multi-day work or before `/clear` on active work.

## Research, Sources & Shell Helpers
- Never clone reference repositories or save downloaded sources in `/tmp`.
- When relying on a web page or PDF you may cite or revisit, save the full copy with `agt-fetch URL` into `sources/` (indexed in `sources/index.tsv`) and read the saved file rather than relying on summarized web-fetch output. Keep supporting excerpts and cut material in `notes/` so fresh sessions after `/clear` can answer deep follow-up questions.
- Never wait with `while pgrep -f` or `ps | grep` (it matches its own shell and hangs). Use native background execution for processes you started; otherwise use `agt-pwait`.
- Run `agt` to list helpers. Use the `research-workspace`, `private-workspace`, or `audit-agent-config` skills when setting up workspaces or checking config drift.
