---
name: julia-env
description: Local Julia installation and Pkg conventions (jinstall versions in ~/.local/bin, startup-file project override, julia-1.7 depot, and secret-safe error truncation). Use when working on Julia files, Project.toml, or Manifest.toml.
---
<!-- edited 2026-12-17T01:15-05:00 gemini-4-neon -->

# Local Julia Environment

- Julia versions are installed in `~/.local/bin` by the `jinstall` script (preferred over `juliaup`) as `julia-X.Y` and `julia-X.Y.Z` (e.g., `julia-1.7`, `julia-1.10`, `julia-1.13`). Use these to test against specific versions.
- `julia` points to whichever version was selected with `jinstall`, not necessarily the newest. Check `julia --version` when it matters.
- Do not modify `~/.local/bin` or run `jinstall` without asking.
- The Julia startup file activates the project in the current directory, which overrides `--project=<other dir>`. To load code from another directory (e.g., a git worktree of an older commit), pass `--startup-file=no`.
- `julia-1.7` is a wrapper script setting `JULIA_DEPOT_PATH=~/.julia-1.7` because 1.7's `Pkg` cannot read `.tar.zst` registries written by newer versions to `~/.julia/registries`. Its packages (e.g., `BenchmarkTools`) live in that separate depot.
- Julia error output may include all environment variables (some are secrets). Truncate or filter it (e.g., `cut -c1-200`) before displaying or logging.
