## Git

- Branches, commit size, merges and releases follow the project's profile (next section).

## Project profile

Each git repository declares a profile: a bundle of workflow settings (git, commits, plan and
handoff files, tests, releases). Full text in `~/.agents/profiles/<name>.md`.
- `small`: commit straight to main; no plan or handoff files; no release steps.
- `large`: a branch per feature, small commits, `merge --no-ff` into main; HANDOFF.md; tests
  pass before each merge; no release steps.

- Declaration: a plain line `Project profile: small` (or `large`; not in a comment or code
  block) in the repo root's `AGENTS.md` (`CLAUDE.md` if there is no AGENTS.md) or in
  `private/AGENTS.md`; in a worktree, look in the main checkout's files too:
  `grep -m1 -Hs '^Project profile:' AGENTS.md CLAUDE.md private/AGENTS.md`. Lines right after
  it that name a setting (`- releases: ...`) override that setting. Precedence: the owner's
  word in the session, those lines, the profile, then the other rules in these files.
- Read the profile file before the first step it governs (branch, commit, merge, plan or
  handoff file, subagent brief), unless its text is already in context.
- No line, or an unknown name: the main session asks the owner once: "This repo has no project
  profile. Is it small or large?", with the two summaries above and "I'll record it in
  AGENTS.md; say 'private' to keep it out of the repo." It writes the line itself (an exception
  to delegating all edits) in `AGENTS.md` (new file if needed; `CLAUDE.md` if only that
  exists) and commits it alone, even on main. For "private": `private/AGENTS.md`, with
  `private/` added to `.git/info/exclude` if not ignored. Never ask again once the line exists.
- Subagents and non-interactive sessions never ask. The main session names the profile in each
  brief; a subagent with no profile in its brief or the files stops before its first commit and
  returns `blocked_on_questions: no project profile`.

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

### 1. Worktree State & `HANDOFF.md` Protocol
- **Single State File (`HANDOFF.md`):** For any multi-step task or worktree, maintain a single `HANDOFF.md` file in the root of that worktree (git-ignored or excluded from final merge commits unless requested). Keep `AGENTS.md` / `CLAUDE.md` strictly for static project rules; keep `HANDOFF.md` strictly for dynamic task state.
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
