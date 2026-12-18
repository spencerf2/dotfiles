-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here
vim.api.nvim_set_keymap("i", "jj", "<Esc>", { noremap = false })

-- Virtual-text diagnostics can't wrap, so long messages truncate at the window
-- edge. (For read-only viewing, LazyVim's <leader>cd shows a wrapped float.)
vim.keymap.set("n", "<leader>cy", function()
  local lnum = vim.api.nvim_win_get_cursor(0)[1] - 1
  local diags = vim.diagnostic.get(0, { lnum = lnum })
  if #diags == 0 then
    vim.notify("No diagnostics on this line", vim.log.levels.WARN)
    return
  end
  local messages = {}
  for _, d in ipairs(diags) do
    table.insert(messages, d.message)
  end
  local text = table.concat(messages, "\n")
  vim.fn.setreg("+", text)
  vim.notify(text, vim.log.levels.INFO, { title = "Yanked diagnostic" })
end, { desc = "Yank Diagnostic Message" })

-- LazyVim's <leader>e opens the explorer at the detected project root, which
-- follows the current buffer's LSP: a .ts file resolves to its package dir,
-- package.json or a file with no LSP resolves to the git root. Swap the two so
-- <leader>e always opens at cwd and <leader>E keeps root detection.
vim.keymap.set("n", "<leader>e", function() Snacks.explorer() end, { desc = "Explorer Snacks (cwd)" })
vim.keymap.set("n", "<leader>E", function() Snacks.explorer({ cwd = LazyVim.root() }) end, { desc = "Explorer Snacks (root dir)" })
