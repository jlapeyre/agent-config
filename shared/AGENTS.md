<!-- edited 2026-12-17T01:15-05:00 gemini-4-neon -->
## Communication & Plain English
- Be direct and factual: state technical facts immediately without filler, dramatic contrast, or rhetorical transitions.
- Write plans, reports, and questions in plain, self-contained English: full sentences, concrete file/concept names rather than bare codes (`C4`, `E7`), and brief explanations of acronyms or domain terms.
- Decide routine technical choices yourself and mention them briefly. When asking the owner a question, group questions together (at the top of the document or in chat) with enough context, options, and trade-offs to answer without hunting through other files.

## Opening Files & Applications
- Never open, display, or pop up a file or application (`open`, `xdg-open`, `emacsclient`, `code`, browser, preview) unless explicitly asked. Write the file and report its full path.

## Markdown & Provenance
- Align columns in markdown tables so they are readable as plain text.
- When finished editing a prose markdown file (report, plan, README, rules—not changelogs, logs, generated files, or fetched sources), run `agt-stamp -m <model-id> FILE...` to record `<!-- edited YYYY-MM-DDTHH:MM±HH:MM <model-id> -->` at line 1 (or right after YAML front matter; newest first, max 10).

## Git
- For small/personal repos or minor fixes, commit directly on `main` with clear messages.
- For larger multi-step features or shared repos, use a branch with small commits and merge into `main` with `--no-ff`.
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
- Run `agt` to list available helpers. Use the `research-workspace` or `private-workspace` skill (`agt-init`) when setting up a research folder or an opt-in stealth `private/` directory.
