# Project profile: large

For a large project: users or collaborators, a history worth reading, or several agents working
in parallel. Lines right after the project's `Project profile:` line override single settings
below.

- git: a branch per feature or fix; no commits straight to main. At the end of a theme of work,
  `git merge --no-ff` into main with a message summing up the theme, so `git log
  --first-parent main` is the high-level history and the branch commits are the detail.
- commits: small commits, one logical change each, with clear messages.
- docs: HANDOFF.md as in the delegation rules; a plan file for work that spans sessions.
- tests: the full suite passes before every merge into main; new behavior and bug fixes get
  tests; if the branch was pushed and CI runs on it, CI is green before the merge.
- cleanup: new to an existing repo with much to fix? First a branch of changes that leave
  observable behavior alone (docs, cleanup, refactors), merged on its own; behavior changes
  follow on their own branches.
- releases: none (no version bump, CHANGELOG entry or tag) unless the owner asks.
