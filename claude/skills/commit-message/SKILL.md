---
name: commit-message
description: "Generate a commit message for staged changes"
---

Please give me a simple/brief commit message based on **only the staged changes** (`git diff --cached`). Do not consider unstaged or untracked files. I'll handle the rest. Only include a body if the subject line can't tell the full story.

# Writing Commit Messages

## Conventional Commits prefix

Always prefix the subject line with a type: `feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `test:`, `perf:`. Use a scope in parentheses when it adds clarity: `feat(rls):`, `fix(auth):`.

## Imperative mood

From: [https://cbea.ms/git-commit/](https://cbea.ms/git-commit/)

- If applied, this commit will _your subject line here_

For example:

- If applied, this commit will _refactor subsystem X for readability_
- If applied, this commit will _update getting started documentation_
- If applied, this commit will _remove deprecated methods_
- If applied, this commit will _release version 1.0.0_
- If applied, this commit will _merge pull request #123 from user/branch_

Notice how this doesn't work for the other non-imperative forms:

- If applied, this commit will _~~fixed bug with Y~~_
- If applied, this commit will _~~changing behavior of X~~_
- If applied, this commit will _~~more fixes for broken stuff~~_
- If applied, this commit will _~~sweet new API methods~~_

## Rule 7: Use the body to explain what and why vs. how (only when needed)

A body is optional. If the subject line is self-explanatory, skip it. When you do include one, just focus on making clear the reasons why you made the change in the first place—the way things worked before the change (and what was wrong with that), the way they work now, and why you decided to solve it the way you did.
