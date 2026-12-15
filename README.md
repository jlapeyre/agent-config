<!-- edited 2026-12-15T18:24-05:00 claude-opus-5-5 -->
<!-- edited 2026-12-14T23:25-05:00 claude-opus-5-5 -->
# agent-config

Vendor-neutral configuration and helper scripts for coding agents, kept under git and installed into
`$HOME` as symlinks. The shared rules are in `shared/`; the Claude Code-specific parts are in
`claude/` and `hooks/`. Only Claude Code is set up so far: `claude/CLAUDE.md` imports the shared
rules (`shared/AGENTS.md`, linked as `~/.agents/AGENTS.md`), and no other agent's configuration
points to them yet.

Supports Linux and macOS.

## Problems this repository addresses

| Problem                                         | Addressed by              | Checked by          |
|-------------------------------------------------|---------------------------|---------------------|
| Agent configuration is scattered and untracked  | `links.txt`, `install.sh` | script              |
| One set of rules should serve any agent product | `shared/AGENTS.md`        | one agent so far    |
| The helpers need tools a stock Mac lacks        | `agt-doctor`, CI          | script, CI          |
| Agents pad prose, write shorthand, pop up files | Style, Opening files      | rule text, partly   |
| Git history should show themes and single steps | Git                       | rule text           |
| Small repositories need a lighter git workflow  | nothing yet (see Git)     | not yet             |
| Long sessions fill the context and burn tokens  | Delegation                | rule text           |
| Work is lost between sessions or made public    | `HANDOFF.md`, `private/`  | script, rule text   |
| Rules cannot stop a wrong model or check a plan | `claude/agents/`, Models  | settings, rule text |
| Facts for some file types would load everywhere | `claude/rules/`           | Claude Code         |
| Wait loops never end; kills can hit the agent   | Processes                 | hook, tests         |
| Commands hang, flood context or print secrets   | `agt-run`                 | tests               |
| Agents cite a summary of a page, not the page   | `agt-fetch`, `agt-ws`     | hook, rule text     |
| An agent does not know its worktree and branch  | `agt-git-state`           | tests               |
| Documents do not show their edit time and model | `agt-stamp`               | tests               |
| Agents ask more than the owner can answer       | `agt-questions`           | rule text, tests    |

Each part states its problem where it is described. Checked by: *script*, *hook*, *settings*,
*CI* and *Claude Code* act on their own; *tests*: a tested helper that an agent must choose to
run; *rule text*: nothing checks it.

## Requirements

- Required: bash 4.4+ and GNU coreutils, findutils and sed first in PATH; git, curl, procps
  (ps, pgrep); jq (for the `agt-guard-bash` hook); flock and pandoc (for `agt-fetch`); python3
  (for `agt-fetch` and the `agt-log-web` hook); `~/.local/bin` on PATH (for the `agt` links).
- Optional: poppler (pdftotext, pdfinfo), shellcheck.
- macOS: `brew install bash coreutils findutils gnu-sed flock pandoc jq`, with Homebrew bash and
  the GNU tools' `gnubin` directories ahead of /usr/bin in PATH.

A stock Mac has bash 3.2 and the BSD tools, which the helpers cannot use. `bin/agt-doctor`
checks all of this and prints the install command (brew, or apt-get) and the PATH lines for
sh/bash/zsh and fish; exit 1 if a required item is missing.

Start Claude Code from a shell that has this PATH: hooks and the commands Claude Code runs inherit
it, and `agt-guard-bash` allows every command when it cannot find `jq`.

## Install, check, uninstall

    ./install.sh -n             # dry run: print what would change, change nothing
    ./install.sh                # make the links listed in links.txt (idempotent)
    ./install.sh --check        # report only; exit 1 if any link is missing, wrong or broken
    ./install.sh --uninstall    # remove links that point into this repo (add -n for a dry run)
    bin/agt-doctor              # check the prerequisites only

- `install.sh` first runs `bin/agt-doctor` (not with `--uninstall`): one `need`, `path` or `want`
  line per problem, then `fix` lines, or one `ok` line. It only warns and continues: the links
  need none of these tools, and the exit status is unchanged. `install.sh` itself runs under
  macOS `/bin/bash` 3.2 with the BSD tools, so a stock Mac gets the report.
- A real file or directory already at a link path is moved to
  `${XDG_STATE_HOME:-~/.local/state}/agent-config/backup/<YYYYmmdd-HHMMSS>/<path under ~>`,
  then linked. Nothing real is ever deleted. `--uninstall` does not restore backups; it prints
  where they are.
- Links are absolute paths into the checkout: after moving the checkout, run `./install.sh` again.
- One output line per link: `ok`, `link`, `relink` (was a symlink elsewhere, or dangling), `backup`,
  `prune` (dangling link into this repo in a glob destination directory), `skip` (glob with no
  match); `unlink` and `keep` with `--uninstall`.

## Layout

    shared/AGENTS.md       vendor-neutral global instructions
    claude/CLAUDE.md       imports ~/.agents/AGENTS.md first, then Claude Code-only instructions
    claude/agents/         Claude Code subagents on Fable (deep-worker.md, plan-keeper.md)
    claude/rules/          path-scoped rules (julia.md: *.jl, Project.toml, Manifest.toml)
    hooks/                 Claude Code hooks: agt-guard-bash, agt-log-web (see below)
    bin/agt*, lib/         agt shell helpers and their shared bash code
    tests/                 shellcheck and tests
    .github/workflows/     CI: test.yml runs the tests on Ubuntu and macOS
    links.txt              install manifest
    install.sh             installer
    CHANGELOG.md, VERSION  last release, 0.3.0 (agt -V prints it); no releases are made now

`links.txt` has one `<repo-relative source>  <destination>` per line (`#` comments and blank
lines ignored; a leading `~` is `$HOME`). A source with `*` links each match as
`<destination>/<basename>`; otherwise the destination is the link path. Current entries:

| Source                 | Link                                                                  |
|------------------------|-----------------------------------------------------------------------|
| `shared/AGENTS.md`     | `~/.agents/AGENTS.md`                                                 |
| `claude/CLAUDE.md`     | `~/.claude/CLAUDE.md`                                                 |
| `claude/agents`        | `~/.claude/agents` (whole dir)                                        |
| `claude/rules`         | `~/.claude/rules` (whole dir)                                         |
| `hooks/agt-guard-bash` | `~/.claude/hooks/agt-guard-bash`                                      |
| `hooks/agt-log-web`    | `~/.claude/hooks/agt-log-web`                                         |
| `bin/*`                | `~/.local/bin/<name>`                                                 |
| `shared/skills/*`      | `~/.claude/skills/<name>` (no skills yet: `install.sh` prints `skip`) |

### What each part is for

- `shared/AGENTS.md`: rules for any agent, loaded in every session; one group per problem.
  - Style: no filler. Shorthand in writing for the owner has no rule yet, only `plainenglish/`.
  - Opening files: a file opened in an editor or viewer takes the owner's focus.
  - Git: a merge commit per theme over small commits, so history reads at two levels. Not
    addressed yet: that workflow is more than a small repository needs.
  - Markdown: tables that read as text; edit stamps.
  - Shell helpers: `agt` instead of hand-written loops.
  - Delegation: a long session fills its context and loses its work when it ends. Subagents stop
    at checkpoints and leave `HANDOFF.md`, a short state file, for the next. Nothing counts tokens.
  - `private/`: work files in one place, kept out of the public repository (see Work folders).
  - Questions: when to ask the owner, and where the question goes.
- `claude/CLAUDE.md`: imports those rules, then Claude Code's: the main session only delegates;
  a rule says which model does which work; the settings under Models block the models it forbids.
- `claude/agents/`: a main session that reads no files cannot check the work against the plan.
  `plan-keeper` plans, gates each merge and audits; `deep-worker` takes a twice-failed problem.
- `claude/rules/`: facts for a few file types (here Julia), loaded only for a matching file.
- `hooks/`: an agent can ignore a rule, not a hook (see Processes, Web sources).
- `bin/`, `lib/`: the `agt` helpers; each group below opens with its problem.
- `tests/`, `.github/workflows/`: the helpers must behave the same on Linux and macOS.
- `links.txt`, `install.sh`: the files stay under git, not loose in `$HOME`, and are linked there.

## Not managed

- `~/.claude/settings.json`: Claude Code writes its own state there (permissions, model,
  plugins), so it would churn under git, and a rewrite can replace a symlink with a plain file.
- Runtime state: `~/.claude.json`, `~/.claude/.credentials.json`, `projects/`, `history.jsonl`,
  caches, etc. `~/.claude/skills` is not linked whole (it also holds skills synced from claude.ai).
- `~/.codex`, `~/.gemini`: not yet.

## Settings to add by hand

### Hooks

Register the hooks by hand in `~/.claude/settings.json`, using the stable links (not the
checkout path), so moving the checkout needs only `./install.sh`. A missing hook path silently turns
the hook off. `install.sh` prints a reminder when it creates a hook link. `agt-log-web` is
optional (it only matters for `agt-ws` research workspaces).

    "hooks": {
      "PreToolUse": [{"matcher": "Bash", "hooks": [
        {"type": "command", "command": "$HOME/.claude/hooks/agt-guard-bash"}]}],
      "PostToolUse": [{"matcher": "WebFetch|WebSearch", "hooks": [
        {"type": "command", "command": "$HOME/.claude/hooks/agt-log-web"}]}]}

### Models

Model settings, also by hand in `~/.claude/settings.json`. They enforce what the Model Tiering
rule in `claude/CLAUDE.md` asks for (no Haiku, no Sonnet):

    "availableModels": ["opus", "fable"],
    "env": {
      "CLAUDE_CODE_SUBAGENT_MODEL": "opus",
      "ANTHROPIC_DEFAULT_HAIKU_MODEL": "claude-opus-5-5",
      "CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "2"}

- `availableModels`: only Opus and Fable, for `--model`, `/model`, the `model` setting, `model:`
  in agent and skill files, the Agent tool's `model` argument and the advisor. A blocked subagent
  model runs on Opus instead, with a warning. Side effect: the auto mode classifier (Sonnet) moves
  to the session's model.
- `CLAUDE_CODE_SUBAGENT_MODEL`: the model of a subagent given none; `model: fable` in an agent file
  still wins. Do not set `CLAUDE_CODE_SUBAGENT_MODEL_FORCE`: it overrides the agent files.
- `ANTHROPIC_DEFAULT_HAIKU_MODEL`: the `haiku` alias and background calls (session titles, the
  `web-fetch` agent). It takes a full model ID: update it when Opus changes.
- `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=2`: subagent layers allowed below the main session
  (default 3). A subagent of the main session can start its own, such as `plan-keeper`,
  `deep-worker` or a reviewer; those cannot start more. A skill that fans out subagents works in
  the main session and in its subagents, not below.

Check: `claude -p --model sonnet --output-format json 'Reply OK' | jq '.modelUsage | keys'`
should list only `claude-opus-5-5`.

## `agt`: shell helpers for coding agents

Run `agt` for the list and `agt-X --help` (or `-h`) for usage; `agt X ...` is the same as
`agt-X ...`.

| Command         | Purpose                                                                         |
|-----------------|---------------------------------------------------------------------------------|
| `agt-ps`        | is a process running? (`-p PID`, `-x NAME`, `-f REGEX`); prints `PID cmdline`   |
| `agt-pwait`     | wait until a process is gone; self-match safe; zombies count as gone            |
| `agt-until`     | wait for `port N`, `http URL`, `file P`, `log FILE REGEX`, or `cmd -- ...`      |
| `agt-run`       | run with timeout, capped/truncated, secret-redacted output; exit code kept      |
| `agt-kill`      | TERM a process tree, then KILL; never kills its own ancestors                   |
| `agt-git-state` | repo root, main checkout, branch, upstream, dirty counts, worktrees, `private/` |
| `agt-doctor`    | check prerequisites (bash 4.4+, GNU tools first in PATH, jq, ...); print fixes  |
| `agt-fetch`     | save a web page or PDF as markdown in `./sources`: url/date header, indexed     |
| `agt-ws`        | `init` a research workspace (folders, AGENTS.md rules) or show its `status`     |
| `agt-private`   | `init` a repo's local-only `private/` folder: exclude lines, own git repo       |
| `agt-stamp`     | add or update the edit stamp (time, model ID) atop a prose markdown file        |
| `agt-questions` | questions for the owner: `add` to a repo's ledger, `list` counts, `lint` format |

- Bash scripts that work from any shell or agent; the tools they need are under Requirements.
- Exit codes: 0 ok, 1 condition false or failed, 2 usage, 124 timeout (`agt-run` keeps the
  command's code; 137 if the command ignored TERM and was killed 10 s later). A usage error
  prints the synopsis and `Try 'agt-X --help'` on stderr. `agt-pwait`, `agt-until`, `agt-run`
  time out after 540 s by default, under the Bash tool's 600 s cap.

### Processes: waiting and stopping

A `while pgrep -f X` loop never ends, because the pattern also matches the loop's own command line,
and a kill aimed at a process tree can take the agent's own shell with it. `agt-ps` and `agt-pwait`
ignore their own ancestors and descendants, and `agt-kill` never signals its own ancestors. For a
process the agent started, `run_in_background` is still best.

- `-x NAME` (`agt-ps`, `agt-pwait`) matches differently by system. Linux compares the
  executable's file name, cut to 15 characters; macOS compares the base name of argv[0] at full
  length. A script started as `./build.sh` is `build.sh` on Linux and `bash` on macOS: use `-f`
  for scripts.

`hooks/agt-guard-bash` denies Bash commands with a `while`/`until` loop using `pgrep -f PAT` or
`ps ... | grep PAT`, and points to `agt-pwait`. It allows `pgrep -x`, bracket patterns
(`pgrep -f '[j]ob'`), `grep -v grep`, `kill -0` loops, one-off `pgrep -f`, and mentions in quotes.
It fails open (bad JSON, no `jq`, internal error). Bypass: `AGT_GUARD=off` in the environment, or
`# agt-guard: allow` in the command.

### Running commands

A plain call can hang, flood the agent's context or show a secret. `agt-run`, when an agent uses
it, adds a timeout, caps the output and masks secrets, best effort: `NAME=value` when NAME
contains TOKEN, SECRET, KEY, PASS, AUTH, COOKIE or CREDENTIAL, and literal values (6+ chars) of
such environment variables.

### Web sources and research workspaces

WebFetch hands an agent a summary of a page, and the agent cites the summary as if it were the page.
`agt-ws init DIR` sets up a research workspace (folders under Work folders) and an `AGENTS.md`
telling the agent to save every source it relies on with `agt-fetch` (the page itself, not a
WebFetch summary) and to record claims in `notes/findings.md`. It never overwrites a file; it only
adds `work/` to an existing `.gitignore`. `agt-ws status` shows sizes and the saved sources nothing
mentions. The `hooks/agt-log-web` PostToolUse hook appends each WebFetch/WebSearch call to
`sources/fetch-log.jsonl` when the project or working directory has `sources/index.tsv`, which
`agt-ws init` and `agt-fetch` create; elsewhere it does nothing.

### Work files in a repository

A new session starts with no memory of the last: plans and half-done work that no file records are
redone or contradicted, and the files that record them must stay out of the public history.
`agt-private init` sets up `private/` at the top of a repository's main checkout. It adds
`/private`, `/HANDOFF.md` and `/ORCHESTRATOR_HANDOFF.md` to `.git/info/exclude` (never to a tracked
file), runs `git init` in `private/` without a remote (agents commit there and never push), and
creates the six folders and the files at the top listed under Work folders where missing. It never
overwrites a file, edits a tracked file or commits, and it refuses in a linked worktree. The rules
are in `shared/AGENTS.md` (Private Project Workspace).

An agent in a linked worktree may not know where its checkout's notes are: `agt-git-state` prints
the checkout, worktree and branch, and names the files in the main `private/` to read first.

### Edit stamps

A plan or report does not show when it was last revised, or by which model, so a stale one passes
for current. `agt-stamp` writes the stamp line (line 1 of this file is one); the Markdown rule in
`shared/AGENTS.md` says when.

### Questions for the owner

Agents stop to ask, and collect questions in reports, faster than one person can answer; work waits
on questions that had a reasonable default. `agt-questions add` appends a numbered entry (title,
context pointers, why the owner is needed, options, default) to the repository's ledger,
`private/questions.md`, and prints its ID. `agt-questions list` shows, per ledger, the open and
blocking entries and the age of the oldest open one; `agt-questions lint` checks the format. An
entry is closed by hand. The rules in `shared/AGENTS.md` (Questions for the owner) have agents
decide by default, ask only above a stated bar, and apply a default while a question is open.

## Work folders

`private/`, made by `agt-private init` at the top of a repository's main checkout:

- `briefs/`: what each subagent was told, word for word, one file per run (`<date>-<slug>.md`).
- `agent-reports/`: each subagent's full findings, under the same file name as its brief.
- `plainenglish/`: documents written for the owner rather than for other agents.
- `sources/`: web pages saved with `agt-fetch -d private/sources`, listed in `index.tsv`, and
  cloned repositories in `sources/repos/` (not tracked).
- `cache/`: costly intermediate results (not tracked); `cache/README.md` says how each was made.
- `archive/`: finished work, moved whole with `git mv`; nothing is deleted.
- Files at the top: `README.md` (the index, read first), `AGENTS.md` (rules for agents),
  `decisions.md` (choices made without asking), `questions.md` (the question ledger), `.gitignore`.

A research workspace, made by `agt-ws init DIR` in `DIR`:

- `sources/`: web pages saved with `agt-fetch`, listed in `index.tsv`; the `agt-log-web` hook
  logs WebFetch and WebSearch calls in `fetch-log.jsonl`.
- `notes/`: `findings.md` (each claim, its excerpt and source file); subagents' full findings.
- `work/`: scratch files, listed in `.gitignore`; they may be deleted when the report is done.
- Files at the top: `AGENTS.md` (the workspace rules), `CLAUDE.md` (imports it for Claude Code),
  `.gitignore`, and the report the agent writes.

### Why these folders

Agents write plans, reports, briefs, notes for the owner, downloads and intermediate results
wherever is at hand: the repository root, a `docs/` folder, a temporary directory, or nowhere.
The next session cannot find them, so it downloads and analyses again, or contradicts a decision
it never saw. With the same folder names in every repository, a new agent knows where to look;
`private/README.md` is the index it reads first.

The files hold local paths, unfinished ideas and questions for the owner, so `private/` is listed
in `.git/info/exclude`, where not even the ignore rule shows in public. Its own git repository,
with no remote, gives the files history. `HANDOFF.md` and `ORCHESTRATOR_HANDOFF.md`, the state of
the current task, are excluded the same way at the top of the checkout or worktree.

Each name says what the folder holds, and each kind of document has one place, so a search for
`briefs/` finds the same kind of file in every repository. A brief and its report share a file
name, so a surprising result can be traced to its instructions. `plainenglish/` keeps documents
for the owner apart from the terse files agents write for each other. A `cache/` entry was costly
and is kept; `work/` is scratch, and `private/` has none: throwaway files go in the session's
temporary directory. Finished work moves to `archive/` and is never deleted: disk space is cheap,
redoing work is not.

`sources/` has the same name and job in both layouts: `agt-fetch` saves a page there once and
lists it in `index.tsv`, and the agent cites the saved copy. Two differences: in a repository,
pass `-d private/sources` (the default is `./sources`), and the `agt-log-web` hook does not log
there: it looks for `sources/index.tsv` in the project or working directory. Research workspaces
have no `briefs/` or `agent-reports/` yet: their subagents write findings to `notes/`.

## Tests

`tests/run-tests.sh` runs shellcheck (when installed) and all `tests/test-*.sh` (`test-install.sh`
uses a temporary `$HOME`; `test-fetch.sh` uses a local HTTP server and is skipped without pandoc).
CI (`.github/workflows/test.yml`) runs the tests on Ubuntu and macOS, and shellcheck on Ubuntu,
for pushes to main and `feature/**`, pull requests, weekly and by hand, after `bin/agt-doctor` (a
missing required tool fails the job there). In the Ubuntu job `AGT_TEST_REQUIRE_SELFMATCH=1`
makes test-pwait.sh fail, instead of skip, the naive `while pgrep -f` regression test.
