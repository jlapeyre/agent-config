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

## Shell helpers (`agt`)

- Run `agt` for a list of user-level helpers (`agt-X -h` for usage). Prefer them to hand-rolled loops:
  waiting on processes/ports/files/logs, killing process trees, timeout + capped + secret-redacted output, git state,
  saving a web page as markdown with its url and date (`agt-fetch`), research workspaces (`agt-ws`).
- Never wait with `while pgrep -f X`/`ps | grep X`: it matches its own shell and never ends. Process you started:
  native background execution. Otherwise `agt-pwait`. Orchestrators: pass this line on to subagents that wait on processes.


## Orchestrator & Subagent Delegation Rules

The aim is to minimize token burn and keep both the main session and subagent contexts bounded.

### 1. Task State & `HANDOFF.md` Protocol
- **Single State File (`HANDOFF.md`):** For any multi-step task, maintain a single `HANDOFF.md` per topic at `private/<topic>/HANDOFF.md` (see Private Project Workspace): in the main checkout or, for an agent in a linked worktree, in that worktree's own `private/`, which the orchestrator moves into the main checkout before the worktree is merged or removed. Never at a worktree root: removing the worktree removes it. Agents working in parallel get a topic folder each, so no two share a `HANDOFF.md`. Keep `AGENTS.md` / `CLAUDE.md` strictly for static project rules; keep `HANDOFF.md` strictly for dynamic task state.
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

All agent work files of a repository go in `private/` at the root of its main checkout: plans, reports, handoffs, subagent briefs and reports, documents for the owner, downloaded sources, costly intermediate results. Git ignores it, so it may hold anything, and it outlives sessions and worktrees: read it before redoing work. A repository's own `AGENTS.md` or `CLAUDE.md` may name another place; it takes precedence.

    private/
      README.md                   index: one line per topic: name, status, date, entry file
      AGENTS.md                   project rules for agents (optional; CLAUDE.md also accepted)
      decisions.md                decisions taken without asking the owner: date, topic, decision, why
      ORCHESTRATOR_HANDOFF.md     the orchestrator's state
      <topic>/                    one folder per piece of work, short kebab-case name
        HANDOFF.md                task state (protocol above)
        plan.md, report.md, ...   plan and decisions; findings and results
        briefs/NN-ROLE.md         instructions given to a subagent, numbered in order
        agent-reports/NN-ROLE.md  that subagent's full findings, same number
        plainenglish/             documents for the owner
      sources/                    downloads for all topics, saved with agt-fetch -d .../private/sources
        repos/                    cloned repositories
      cache/                      costly intermediate results; cache/README.md says how each was made
      archive/<topic>/            finished topics, moved whole

- **Location:** `<main>/private/`, where `<main>` is the main checkout (`agt-git-state` prints it; or `dirname "$(git rev-parse --path-format=absolute --git-common-dir)"`). Read it by absolute path from anywhere. Never `git add` or force-add anything in it.
- **Worktrees:** An agent in a linked worktree does not write outside it: it writes to `private/` inside its worktree (same layout, ignored the same way) and reads both, its worktree's copy of a file being the newer. Before merging the worktree's branch or removing the worktree, the orchestrator, in the main checkout, moves each file to the same path under `<main>/private/`, merging the lines of `README.md`, `decisions.md` and `sources/index.tsv` instead of overwriting them; `agt-git-state` lists worktrees that have a `private/`. Never symlink `private/` into a worktree: a `private/` ignore line does not match a symlink.
- **If Missing:** In the main checkout, create it. Unless `git check-ignore -q private` succeeds, add the line `/private` to `"$(git rev-parse --git-common-dir)/info/exclude"`: never committed, applies to all worktrees, safe in any repository. Change a tracked `.gitignore` only if the owner asks. Then create `private/README.md`. In a linked worktree, create `private/` only if `git check-ignore -q private` succeeds there; otherwise ask the orchestrator to add the ignore line.
- **Startup Check:** Before exploring the codebase, read `private/README.md` (the index), `private/AGENTS.md` (or `private/CLAUDE.md`, the project's rules for agents) if present, and your topic's `HANDOFF.md`. Search tools that honor `.gitignore` (ripgrep and tools built on it) skip `private/`: open its files by path, or name it in the search (`rg PATTERN private/`).
- **Reuse:** Before downloading or recomputing, check `sources/index.tsv`, `sources/repos/` and `cache/README.md`. Save whatever took real time or tokens there or in the topic folder, not in `/tmp` or the session scratchpad. In `cache/README.md`, one line per entry: path, what it is, the command that made it, date.
- **Plain English:** Write anything addressed to the owner (questions, decisions, summaries, explanations) as its own file in `<topic>/plainenglish/`, in plain language: full sentences, terms explained. Name it after the file it explains, if any, and start it with a link to that file and its date. Never add plain-language sections to an agent-facing file.
- **Subagents:** The orchestrator saves each brief in `briefs/` and gives the subagent the topic path; the subagent writes its full findings to `agent-reports/` (in its worktree's `private/` if it works in one) and returns a short summary plus that path.
- **Index:** Re-read `README.md` just before editing it (other agents write it too) and change only your topic's line. Files the owner writes stay where the owner put them; edit them only when asked.
- **Nothing Deleted:** Never delete anything in `private/`. A finished topic moves whole to `archive/<topic>/` and its README line says so. Clean up only when the owner asks.
