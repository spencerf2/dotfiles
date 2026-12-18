-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Neovim autoloads the clipboard provider on the first "+ register access and
-- never retries if that one attempt fails, which silently broke every yank for
-- a whole session. Source it up front so yanks never depend on that attempt.
vim.cmd.runtime("autoload/provider/clipboard.vim")
if vim.g.loaded_clipboard_provider ~= 2 then
  vim.notify("Clipboard provider failed to load; run :runtime autoload/provider/clipboard.vim", vim.log.levels.WARN)
end
