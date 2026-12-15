# Project profile: small

For a small project: one owner, few users, a history nobody reads in detail. Lines right after
the project's `Project profile:` line override single settings below.

- git: commit straight to main. No feature branches or merge commits unless the owner asks. A
  worktree branch (parallel agents) is rebased onto main, then merged with `--ff-only`.
- commits: one commit per coherent change, with a clear message; no need to split finer.
- docs: no plan or handoff file required (this relaxes the HANDOFF.md rule); write one only
  when the work will span sessions.
- tests: run the existing tests before each commit; add a test for a fixed bug when cheap.
- releases: none (no version bump, CHANGELOG entry or tag) unless the owner asks.
