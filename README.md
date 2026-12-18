# dotfiles

Shell, git, Neovim, cmux, Ghostty and Claude Code setup for macOS.

## Install

Install [oh-my-zsh](https://ohmyz.sh) first, since `.zshrc` loads it. Then clone
to `~/repos/dotfiles` and run the install script:

```
git clone git@github.com:spencerf2/dotfiles.git ~/repos/dotfiles
~/repos/dotfiles/install.sh
```

The script links the config into the home folder. Anything already in the way
is backed up under `~/.dotfiles-backup`. Two files are copied, not linked, and
only if they don't exist yet: `mise-global/config.toml` to
`~/.config/mise/config.toml`, and `pnpm/rc` to `~/Library/Preferences/pnpm/rc`,
which makes pnpm refuse package versions less than seven days old. That works
from pnpm 10.16 through the rest of the 10 series. pnpm 11 ignores this file for
that setting: it wants `minimumReleaseAge: 10080` in its `config.yaml`, and
waits one day without it.

Before running it:

- `.gitconfig` sets my name and email. A different identity, and git settings
  that belong to one machine or employer, go in `~/.gitconfig.local`, which is
  loaded last. An existing `~/.gitconfig` is moved to the backup folder.
- Shell settings for one machine go in `~/.zshrc.local`.
- The shell config expects `fzf`, `zoxide` and `git-lfs`, and the Claude hooks
  need `jq`.
- `claude/hooks/add-timestamp.sh` calls its user Spencer in what it tells
  Claude. Anyone else has to change the name in that file.
- `claude-cmux-close-all` needs the `cc-delegate` skill, which lives in
  [spencerf2/claude-skills](https://github.com/spencerf2/claude-skills).

It then asks about one optional part, defaulting to no:

- **Claude settings.** Hooks and skills are linked. `CLAUDE.md` and
  `settings.json` are copied once, so later edits to them stay on that machine.
  An existing `~/.claude/settings.json` is kept, and the hooks do nothing until
  the `hooks` block from `claude/settings.json` is added to it. The prompt names
  Codex too, but nothing is installed for it yet.

## Tests

`tests/dotfiles.zsh` runs the install script and the git helpers in a temporary
home folder and throwaway repositories, so it changes nothing.

## Credits

The behavioral guidelines in `claude/CLAUDE.md` are adapted from
[multica-ai/andrej-karpathy-skills](https://github.com/multica-ai/andrej-karpathy-skills)
(formerly forrestchang/andrej-karpathy-skills), which its README offers under
the MIT license.
