---
name: commit-approved
description: Commit the just-approved commit message through Spencer's real gcmsg function (piped stdin, clipboard untouched). Use after /commit-message when Spencer approves the drafted message and asks for the commit.
---

Preconditions — all three, else stop and say what's missing:

1. A commit message was drafted
   - normally via /commit-message
2. Spencer approved it (or asked to commit it)
3. The changes are staged
   - Spencer stages himself (e.g. `gaa`) — never stage on his behalf

## Commit

Pipe the approved message into the real `gcmsg` — interactive zsh so the
function loads; it reads stdin when piped. Never reimplement what it does.
`zle` warnings are noise.

```bash
cd "$(git rev-parse --show-toplevel)" && zsh -ic 'gcmsg' <<'MSG'
<the approved message, verbatim>
MSG
```

Report the `[branch hash] subject` line from the output — no extra
verification commands. If that line is missing, the commit didn't happen:
read the error, don't assume.

`gcmsg` rewraps the body to its own width; that's by design. Don't mention
the rewrap or compare the printed body to the draft.
