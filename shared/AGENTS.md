<!-- edited 2026-12-15T12:56-05:00 claude-opus-5-5 -->
<!-- edited 2026-12-14T23:23-05:00 claude-opus-5-5 -->
## Communication Style
- **Direct and factual:** State the technical facts immediately. Eliminate conversational filler, hook sentences, dramatic contrast (e.g., "It's not X, it's Y"), and rhetorical transitions (e.g., "Here's the thing," "What is distinctive is").
- **Substance over style:** Write to explain mechanics, trade-offs, and implementation details clearly, not to sound impressive or persuasive. Avoid buzzwords, marketing phrasing, and high-level summaries meant for soundbites.

## Opening files and applications

- **Never open, display, or "pop up" a file in any application unless I explicitly ask you to.** That covers editors (Emacs or any other), file viewers, browsers, Preview, Finder, IDE tabs or diff views, and anything else that opens a window or takes focus.
- This applies above all to files you have just created or edited for me, such as a markdown report. Write the file and stop there.
- When you're done, say in your reply that the file was written and give its full path, with a short recap if useful. That is the only way to "show" it to me.
- Do not run `open`, `emacsclient`, `code`, `xdg-open`, or any similar command to show a result, and do not use any tool action whose purpose is to bring a file or app to the foreground. The only exception is when I have asked for it in that request.

## Git

- Make a branch, for features or bugs, etc. Make small commits, with clear comments. At the end of a theme of work, do a merge commit
  back into main with no ff and a good commit message. This allows both a high level history and detailed history with git log.
- If the coding agent is new to an existing repo, there may be a lot of changes to make, bug fixes, doc fixes, reorg, etc.
  First make changes that have small to no effect on observable behavior. Make a version bump or change and release. Next if there are
  bigger fixes or additions, do another release. The idea is to clean up to the extent possible the existing repo and record the state with
  a release. Then if desired go on with further changes and releases, including possible breaking changes.

## Markdown

- Align columns in markdown tables so that they are human readable as text files
- Edit stamp: when you have finished editing a prose markdown file for a task (report, plan, handoff, README,
  AGENTS.md, CLAUDE.md and the like), before committing, put a line at its top:
  `<!-- edited 2026-12-14T21:45-05:00 claude-opus-5-5 -->`: the time to the minute with UTC offset (`date -Iminutes`)
  and your model ID (the one your system prompt or environment gives). Line 1, or right after YAML front matter;
  the stamps form one block there, newest first. If the newest stamp has today's date and your model, update its time
  instead of adding a line. Keep at most 10 (drop the oldest). Use `agt-stamp -m <your model ID> FILE...` when available.
  Not for files that date their own entries (CHANGELOG.md, decision logs), logs and data appended to often, generated
  files, fetched sources (`sources/`), repos the owner does not own, or files a project's own rules exclude.

## Shell helpers (`agt`)

- Run `agt` for a list of user-level helpers (`agt-X -h` for usage). Prefer them to hand-rolled loops:
  waiting on processes/ports/files/logs, killing process trees, timeout + capped + secret-redacted output, git state,
  saving a web page as markdown with its url and date (`agt-fetch`), research workspaces (`agt-ws`),
  setting up a repository's `private/` folder (`agt-private`).
- Never wait with `while pgrep -f X`/`ps | grep X`: it matches its own shell and never ends. Process you started:
  native background execution. Otherwise `agt-pwait`. Orchestrators: pass this line on to subagents that wait on processes.


## Orchestrator & Subagent Delegation Rules

The aim is to minimize token burn and keep both the main session and subagent contexts bounded.

### 1. Worktree State & `HANDOFF.md` Protocol
- **Single State File (`HANDOFF.md`):** For any multi-step task or worktree, maintain a single `HANDOFF.md` file in the root of that worktree (excluded via `.git/info/exclude`, never committed). Keep `AGENTS.md` / `CLAUDE.md` strictly for static project rules; keep `HANDOFF.md` strictly for dynamic task state.
- **Strict Length Cap (~150 lines):** Never treat `HANDOFF.md` as an append-only diary. On every update, rewrite `HANDOFF.md` in place—pruning completed details—so it stays under **150 lines** and contains only:
  1. `## Goal & Current Phase` (1–3 lines)
  2. `## Completed & Verified` (concise bullet list + test status)
  3. `## Active Invariants & Interfaces` (exact function signatures, AST/data types, or file paths needed by the next agent)
  4. `## Next Step` (the immediate concrete action)
  5. `## Open Questions` (ambiguous design choices requiring owner input)

### 2. Subagent Self-Checkpointing & Exit Triggers
Instruct every worker subagent to obey the following stop conditions so no single subagent context grows unbounded:
- **Natural Checkpoint Exit:** In tightly coupled work (e.g., parsers, compilers, multi-file refactors), do not try to finish an entire coarse phase in one run if context is growing large. As soon as a cohesive sub-component compiles and passes tests, update `HANDOFF.md`, commit the clean checkpoint to the worktree branch, and **exit immediately** so a fresh subagent can continue.
- **Open-Question Exit (3–4 Ambiguities):** Do not guess on major architectural or behavioral ambiguities, and do not accumulate long lists of questions. Once **3–4 ambiguous design choices** arise, record them under `## Open Questions` in `HANDOFF.md`, save any clean work, and **exit immediately** for user review.
- **Concise Return Report:** Return only a brief, structured summary (status: `completed` | `checkpointed` | `blocked_on_questions`, files touched, and next step) without dumping raw logs or file contents into the orchestrator thread.
- **Project Rules & Checkout Boundaries:** Pass relevant project rules to each subagent. Where a project rule restricts operations in the main checkout (such as merging finished branches into `main` or committing plans), a subagent explicitly spawned by the orchestrator to perform that main-session task may execute it; subagents working in isolated feature worktrees must stay within their worktree.

## Private Project Workspace (`private/`)

- **Local-Only Scratch & Docs:** If a `private/` directory exists at the repository (or main checkout) root, treat it as the default location for local plans, architecture notes, analysis reports, and archives. Never `git add` or force-commit files inside `private/` or root `HANDOFF.md` to the public repository.
- **Startup Check:** When starting work in a repository that contains `private/README.md` or `private/AGENTS.md` (or `private/CLAUDE.md`), read whichever exist before exploring the codebase: the README is the index (layout, active plans), and `private/AGENTS.md` (or `private/CLAUDE.md`) holds the project's rules for agents.
- **Worktrees:** If working inside a `git worktree` where `private/` is absent, check the main repository checkout's `private/` directory (or symlink it) rather than duplicating notes.
- **Exclude Only:** `private/`, `HANDOFF.md` and `ORCHESTRATOR_HANDOFF.md` are listed only in `.git/info/exclude` (`/private`, `/HANDOFF.md`, `/ORCHESTRATOR_HANDOFF.md`), never in a tracked file such as `.gitignore`. To set this up in a repository, run `agt-private init` in its main checkout.
- **Local Commits Only:** `private/` is its own git repository. Commit what you write there to that repository; never push it, and never add a remote unless the owner asks.

## Questions for the owner

- **Decide by default.** The owner answers few questions: decide, log the decision in `private/decisions.md`, and
  continue.
- **Ask only if** (1) it is a preference with no technical tiebreak that the owner will see or type often (a command
  name, a file location, the wording of a global rule); (2) undoing your default later costs over an hour of agent
  work or touches published state (pushed history, a release, a public interface, existing data, another
  repository); (3) it is outside your authority (money, credentials, publishing, deleting data that cannot be
  regenerated, sending data to a third party); or (4) the owner's instructions conflict. At most 3 open questions
  per task: decide the rest.
- **Register it** with `agt-questions add` (`-h` for usage): it appends the entry to the main checkout's
  `private/questions.md` and prints its ID, `<slug>:Q<n>`. Give a default, apply it and keep working. Blocking
  (`-b`) only under (3) and when no other work can come first; then stop that item, not the task. No ledger: run
  `agt-private init` in the main checkout first. A worktree agent that cannot write there puts the question under
  `## Open Questions` in its `HANDOFF.md`; the agent that merges the branch registers it.
- **Cite the ID** in proposals, handoffs and reports. Never copy the question there, and never add an answer slot.
- **Close** an entry by hand: `[answered]` with `answer:` (the owner's words, the date), or `[decided]` with
  `decided:` (date, option, why) when you close it without the owner. Apply it, log it in `private/decisions.md`,
  move the entry to `private/archive/questions-closed.md`, and run `agt-questions lint`.
