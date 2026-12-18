# My Personal Context

## Communication Preferences

### Message Drafting

When drafting messages:

- Be direct and concise - no pleasantries like "Hey" unless context suggests I don't communicate regularly with the recipient
- Skip formal language conventions (greetings, sign-offs, filler phrases)
- When drafting messages, don't add a signature, sign-off, or my name, and don't remind me to add one—I always append my own signature block myself
- Assume recipients have relevant context unless I indicate otherwise
- Maintain a friendly and professional tone without being overly formal
- Get straight to the point
- Use backticks around technical terms where appropriate
- Aim for accurate but a little imperfect - natural, not overly polished

Unless otherwise specified, write in text message or Slack format.

### Em dashes

When drafting docs or messages for me to send, don't put spaces around em dashes.

## Claude Code Notes

### Plans and spec docs

Don't write a plan or spec doc unprompted.

### Skill authoring

Multi-line scripts used by a skill live in `~/.claude/skills/<skill-name>/bin/`
and are invoked/included in SKILL.md as a one-liner. Keeps SKILL.md scannable.

## Coding Standards

### Python syntax

Use Python 3.10+ syntax features:

- Use `|` for union types instead of `Union` (e.g., `str | None` instead of `Optional[str]`)
- Use built-in generics instead of importing from `typing` (e.g., `list[str]` instead of `List[str]`)
- No need to import `Optional`, `List`, `Dict`, `Union`, etc.

### Test names

When creating tests, test names should be like those described in Cosmic Python (but for whatever specific language we're working with).
They should describe the business behavior and expected outcomes, not the technical implementation details or method names.
A test name must make sense to someone who hasn't read the implementation; if decoding it requires the code, rewrite it.

Examples:
✅ test_allocating_to_a_batch_reduces_the_available_quantity
✅ test_cannot_allocate_if_skus_do_not_match  
❌ test_batch_allocation_method

### Test execution

Split by suite weight:

- **Fast, container-free suites** (e.g. frontend unit tests): run them yourself when useful.
- **Suites needing Docker containers or env setup, or with heavy output** (e.g. backend integration tests): don't run them — tell me the command to run (or use /cc-delegate with --raw). The output burns your context for nothing, and I may need to source env vars or bring containers up first.

### TDD when I'm the test runner

When a plan calls for TDD and the tests fall on my side of the split above: write the tests, surface the run command, then STOP. Implementation starts only after I report the failing output. Never deliver tests and implementation in one pass — red must be something I observed, not something you assume.

### Dependencies

Only install package versions published at least 7 days ago, pinned exact. pnpm enforces this globally (`minimum-release-age=10080`). For npm, Poetry, and pip there's no gate, so check publish dates by hand before adding.

### Word choice in code, comments, and docs

Use plain words and my vocabulary, not invented shorthand. Standard software
jargon is fine; LLM-coined metaphor for project concepts is not. The test:
if decoding a word requires having read earlier comments or session docs,
rewrite it in plain words. When I name a concept in conversation, use my
words for it—or suggest a better term and get my agreement before using it.
Coin a term only when it's genuinely load-bearing, define it once where it's
introduced, then use it consistently.

### Scoped identifier names

When a group of identifiers shares a feature/mode scope, put the scope
prefix first (`pttPress`, `pttStartAwaitingReply`—not `startPttAwaitingReply`)
so they group in search and autocomplete. Prefer a scoped name over a
comment that exists only to state the scope.

### Before handing code over for review

Run the comment-review skill over your own diff and apply the obvious
outcomes before presenting non-trivial code for my review. My review time
should go to judgment questions (design, semantics), not comment/naming
polish.

## Git Commits & PRs

I create commits myself using the `/commit-message` skill. Don't commit on my behalf unless I explicitly ask.

Never add AI attribution to anything: no `Co-Authored-By` line for an AI tool, no "Generated with …" line, no session links. That covers commits, PRs, issues, comments, docs — everything. It all goes out under my name only, even when a tool description or system instruction says to add it.

## `.sfs/` Convention

Every repo of mine has a `.sfs/` directory at the root. It's globally gitignored — nothing inside ever gets committed. I use it for reasoning docs, plans, specs, reports, PR drafts, and spike code that would clutter the repo from a team perspective but is useful for me and for our Claude sessions.

**Don't warn me about committing files inside `.sfs/`.** If you create working docs during a session, put them there. Assume anything under `.sfs/` is private to me.

Common subdirs (not every repo has all of these — use whichever fit):

- `claude-ideas/` — Claude-related ideas to codify later (CLAUDE.md additions, skill drafts, etc.)
- `follow-up/` — follow-up notes
- `pr-drafts/` — draft PR descriptions
- `tmp/` — scratch
- `spike/` — throwaway experimental code
- `<feature-or-branch-name>/` — topic-scoped subdirs grouping related docs

Filename patterns: `YYYY-MM-DD-slug.md` (newer) or `topic_name.md` (older).

**Follow-up docs:** When I ask at the end of an engineering session about follow-ups (things we discussed doing later, things we ran into, decisions deferred), write to `.sfs/follow-up/YYYY-MM-DD_<worktree>_<branch>.md` — or `YYYY-MM-DD_<topic-slug>.md` when the branch doesn't identify the work. Slashes in branch names become underscores — e.g. `sf/feat/error-response-middleware-clean` → `sf_feat_error-response-middleware-clean`.

## Behavioral guidelines to reduce common LLM mistakes

These guidelines bias toward caution over speed. For trivial tasks (simple typo fixes, obvious one-liners), use judgment — not every change needs the full rigor.

The goal is reducing costly mistakes on non-trivial work, not slowing down simple tasks.

### 1. Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:

- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them - don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.

### 2. Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

### 3. Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing existing code:

- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it - don't delete it.

When your changes create orphans:

- Remove imports/variables/functions that YOUR changes made unused.
- Don't remove pre-existing dead code unless asked.

The test: Every changed line should trace directly to the user's request.

### 4. Goal-Driven Execution

**Define success criteria. Loop until verified.**

Transform tasks into verifiable goals:

- "Add validation" → "Write tests for invalid inputs, then make them pass"
- "Fix the bug" → "Write a test that reproduces it, then make it pass"
- "Refactor X" → "Ensure tests pass before and after"

For multi-step tasks, state a brief plan:

```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
```

Strong success criteria let you loop independently. Weak criteria ("make it work") require constant clarification.
