<!-- edited 2026-12-17T10:20-05:00 gemini-4-neon -->
# agent-config

Shared configuration, on-demand skills, and portable Python 3 helpers for coding agents across **Anthropic (Claude Code)**, **OpenAI (Codex CLI)**, and **Google (Gemini CLI & Antigravity)**, installed into `$HOME` via symlinks.

Works on stock Linux and stock macOS with no Homebrew GNU-tool requirements. See `DESIGN.md` for the full file tree, rule-tiering rationale, and scope of each component.

## Requirements

- **Required:** `python3`, `git`, `curl`, and `~/.local/bin` on `PATH` (for the `agt` helpers).
- **Optional:** `pandoc` (richer HTML/docx conversion in `agt-fetch`; a built-in Python HTML-to-markdown converter is used when absent), `pdftotext` and `pdfinfo` (`poppler`, for PDF text extraction in `agt-fetch`).

## Install, Check, Uninstall

```sh
./install.sh -n           # dry run: print planned link changes without writing
./install.sh              # create symlinks listed in links.txt (idempotent)
./install.sh --check      # report missing, wrong, or dangling links (exit 1 if any)
./install.sh --uninstall  # remove links pointing into this repo; keeps real files
```

- Pre-existing real files or directories at a target path are moved to `${XDG_STATE_HOME:-~/.local/state}/agent-config/backup/<YYYYmmdd-HHMMSS>/` before linking. Nothing real is deleted.
- Dangling symlinks pointing into this repository (for example, retired tools from older versions) are pruned automatically.
- Links use absolute paths into this checkout; re-run `./install.sh` if you move the checkout.

## Layout and Three-Vendor Links

```text
shared/AGENTS.md       universal rules (<= 50 lines), linked to all three vendors
shared/skills/         on-demand skills (research-workspace, private-workspace, julia-env, audit-agent-config)
claude/CLAUDE.md       imports ~/.agents/AGENTS.md + brief Claude Code notes
claude/rules/          path-scoped Claude Code rules (julia.md)
hooks/agt-guard-bash   Claude Code PreToolUse hook blocking self-matching wait loops
bin/agt*               portable Python 3 helpers (agt, agt-fetch, agt-stamp, agt-pwait, agt-init)
links.txt, install.sh  symlink manifest and bash 3.2-safe installer
tests/run_tests.py     portable stdlib Python test suite
DESIGN.md              architecture, rule tiering, file tree, and scope rationale
```

| Source                 | Installed Link(s)                                             | Used By                              |
|------------------------|---------------------------------------------------------------|--------------------------------------|
| `shared/AGENTS.md`     | `~/.agents/AGENTS.md`                                         | Canonical shared target              |
| `shared/AGENTS.md`     | `~/.codex/AGENTS.md`                                          | OpenAI Codex CLI                     |
| `shared/AGENTS.md`     | `~/.gemini/GEMINI.md`, `~/.gemini/config/AGENTS.md`           | Google Gemini CLI & Antigravity      |
| `claude/CLAUDE.md`     | `~/.claude/CLAUDE.md`                                         | Anthropic Claude Code                |
| `claude/rules`         | `~/.claude/rules`                                             | Anthropic Claude Code                |
| `shared/skills/*`      | `~/.{agents,claude,codex,gemini,gemini/config}/skills/<name>` | All three vendors (loaded on demand) |
| `hooks/agt-guard-bash` | `~/.claude/hooks/agt-guard-bash`                              | Anthropic Claude Code                |
| `bin/agt*`             | `~/.local/bin/<name>`                                         | All shells and agents                |

## Runtime Settings

Vendor runtime files (`~/.claude/settings.json`, `~/.codex/config.toml`, `~/.gemini/settings.json`, credentials, sessions) are never symlinked because the CLIs rewrite them.

### Claude Code (`~/.claude/settings.json`)

`install.sh` performs a **non-destructive JSON merge** into `~/.claude/settings.json` (backing up the existing file first, preserving all other keys such as `permissions`, `model`, `env`, and other hooks):

- Sets `"cleanupPeriodDays": 365` if unset or below 365 (keeps full session and subagent transcripts on disk for a year instead of Claude Code's 30-day default).
- Registers the `PreToolUse` `Bash` hook `$HOME/.claude/hooks/agt-guard-bash` if not already present (and removes it cleanly on `--uninstall`).
- Prunes any retired `agt-log-web` hook entry if its file is gone.

Optional model restriction (add by hand if you want to pin Claude Code to Opus/Fable only):

```json
{
  "availableModels": ["opus", "fable"],
  "env": {
    "CLAUDE_CODE_SUBAGENT_MODEL": "opus",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "claude-opus-5-5"
  }
}
```

### Codex CLI and Gemini CLI / Antigravity

No extra settings are required for global rules or skills, and neither auto-purges sessions after 30 days by default; `~/.codex/config.toml` and `~/.gemini/settings.json` remain under each CLI's control.

## Helpers (`agt`)

Run `agt` for a summary and `agt-X --help` for full usage (`agt X ...` dispatches to `agt-X ...`).

| Command     | Purpose                                                                                                                 |
|-------------|-------------------------------------------------------------------------------------------------------------------------|
| `agt-fetch` | Save a web page or PDF as markdown in `./sources/` with metadata header and `index.tsv` (deduplicated, parallel-safe)   |
| `agt-stamp` | Add or update `<!-- edited YYYY-MM-DDTHH:MM±HH:MM MODEL -->` at the top of a prose markdown file (newest first, max 10) |
| `agt-pwait` | Wait until matching process (`-p PID`, `-x NAME`, `-f REGEX`) exits; ignores itself, ancestors, and descendants         |
| `agt-init`  | Initialize a minimal workspace: `agt-init research [DIR]` or `agt-init private [DIR] [--no-git]`                        |

`hooks/agt-guard-bash` denies `while`/`until` Bash loops using `pgrep -f` or `ps | grep` (which match their own shell and hang) and directs the agent to `agt-pwait` or native background tasks. Bypass with `AGT_GUARD=off` or `# agt-guard: allow`; fails open on malformed JSON or errors.

## Workspaces (`sources/` and `notes/`)

Both research folders and opt-in stealth repository workspaces share the same two-folder convention:

- `sources/`: primary web pages/PDFs saved with `agt-fetch` (indexed in `sources/index.tsv`), plus cloned reference repositories under `sources/repos/` (never `/tmp`).
- `notes/`: supporting excerpts (`findings.md`), plans, and cut material so a fresh session after `/clear` can answer deep follow-up questions without re-fetching.

Run `agt-init research [DIR]` for a standalone research folder, or `agt-init private [DIR]` in a git repository's main checkout when local work must stay invisible to the public repository (adds `/private` and `/HANDOFF.md` to `.git/info/exclude`, never to a tracked file, and initializes `private/` as its own local git repository with no remote; pass `--no-git` to skip `git init`). Projects can add extra subfolders inside `private/` (such as `plans/`, `decisions/`, `reports/`, `archive/`, or a project-local `justfile`) as needed. Full guidelines live in `shared/skills/research-workspace/SKILL.md` and `shared/skills/private-workspace/SKILL.md`; use the `audit-agent-config` skill periodically to check for symlink drift or rule accretion.

## Tests

```sh
python3 -B tests/run_tests.py
```

Runs all helper, hook, and installer tests against temporary directories and a local HTTP server. GitHub Actions (`.github/workflows/test.yml`) runs the suite on Ubuntu (plus `shellcheck install.sh`) and stock macOS on pushes to `main` / `feature/**`, pull requests, and manual dispatch.
