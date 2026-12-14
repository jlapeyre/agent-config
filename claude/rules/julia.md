---
paths:
  - "**/*.jl"
  - "**/Project.toml"
  - "**/Manifest.toml"
---

## Julia

- Julia versions are installed in ~/.local/bin by the `jinstall` script (a simpler alternative to juliaup, preferred here)
  as `julia-X.Y` and `julia-X.Y.Z` (e.g. julia-1.7, julia-1.10, julia-1.13). Use these to test against specific versions.
- `julia` points to whichever version was selected with `jinstall`, not necessarily the newest. Check `julia --version` when it matters.
- Don't modify ~/.local/bin or run `jinstall` without asking.
- The Julia startup file activates the project in the current directory, which overrides `--project=<other dir>`.
  To load code from another directory (e.g. a git worktree of an older commit), pass `--startup-file=no`.
- `julia-1.7` is a wrapper script that sets `JULIA_DEPOT_PATH=~/.julia-1.7`, because 1.7's Pkg can't read the
  `.tar.zst` registry newer Julias write to ~/.julia/registries. Pkg works on 1.7 with no extra setup;
  its packages (e.g. BenchmarkTools) are installed in that separate depot.
- All installed versions, including 1.9, start and run Pkg normally (checked 2026-12-03).
- Julia error output may include all environment variables (some are secrets). Truncate it (e.g. `cut -c1-200`).
