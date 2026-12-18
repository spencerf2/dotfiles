# Engineering flow: build modes, review gates, test runs

Loaded via `CLAUDE.local.md` symlinks in each engineering repo/worktree
(`gwta` creates them; other repos add the symlink manually). Applies when
we're building — implementing a PR, TDD cycles. Ignore it for pure
discussion, research, or planning sessions.

## Review at settled boundaries

Spencer's review time goes to artifacts that are done changing —
understanding built on moving code expires. The boundaries:

1. The design conversation, before code.
2. The tests, at red — they're the contract, and near-final.
3. The cumulative diff against the base branch, at green — after the
   robot passes (/pre-pr-review, CodeRabbit, or the repo's equivalent).

Never present intermediate implementation states for review. Commits are
rewind points and archaeology, not review units: staging commits freely
doesn't obligate staged reviews — the review artifact is the cumulative
diff of the unit under review.

These boundaries repeat **per unit of work**, not once per feature: a
large feature built across multiple PRs or task blocks hits tests-at-red
and green many times, and every green is a stop — Spencer reviews there,
while the block is fresh, then commits. The next block starts only from
that reviewed, committed baseline. Never batch a multi-block feature
into one end-of-feature review.

## Two build modes — the PR's spec doc records which applies

In both modes, green is a hard stop for Spencer's review. The modes
differ only in whether he also gates red and who drives the test runs.

**Staged gates (default).** The TDD red gate from the global CLAUDE.md:
write the tests, surface the run command, STOP. Spencer runs them and
reports red; implementation starts only then. Same handoff at green.

**Small-PR mode (explicit opt-in only — Spencer says so, or the spec doc
records it).** Claude drives end-to-end: tests → red run → implementation
→ green run, kicking off test runs autonomously and recording each result
in the spec doc. Hard stop after green: no further changes until
Spencer's single review — tests first, then the diff.

## Test runs

- Directory scope, not single files: extra tests are cheap; the full
  suite is not.
- During build stages, kicking off runs autonomously is fine. The moment
  Spencer is reviewing, every run needs his explicit go — he sequences
  runs around review and commits.
- Repo-specific runners own the mechanics (e.g. a repo's
  integration-test skill: completion markers, log extraction). Never
  read raw test output — extract the summary and failures.
