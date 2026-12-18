return {
  "sindrets/diffview.nvim",
  cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory", "DiffviewToggleFiles" },
  keys = {
    { "<leader>gv", "<cmd>DiffviewOpen<cr>", desc = "Diffview: open (working tree)" },
    { "<leader>gV", "<cmd>DiffviewClose<cr>", desc = "Diffview: close" },
    { "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", desc = "Diffview: file history (current)" },
    { "<leader>gH", "<cmd>DiffviewFileHistory<cr>", desc = "Diffview: branch history" },
  },
  opts = {
    enhanced_diff_hl = true,
    hooks = {
      diff_buf_read = function(bufnr)
        -- Rev-side buffers (diffview:// URIs) are git blobs, not files on disk,
        -- so LSP diagnostics there (unresolvable imports etc.) are just noise.
        if vim.api.nvim_buf_get_name(bufnr):match("^diffview://") then
          vim.diagnostic.enable(false, { bufnr = bufnr })
        end
      end,
      diff_buf_win_enter = function(bufnr, winid, ctx)
        -- Diff mode resets 'wrap', but LazyVim's wrap_spell autocmd re-enables
        -- it only in whichever window is current when the filetype loads, so
        -- the two panes can end up mismatched. Force both sides to agree.
        local prose = { markdown = true, text = true, gitcommit = false }
        vim.wo[winid].wrap = prose[vim.bo[bufnr].filetype] or false

        -- Concealed markup (md backticks etc.) reveals only under the focused
        -- window's cursor, so the panes can never match — and conceal shifts
        -- wrap points, making them drift. Show markup literally in diffs.
        vim.wo[winid].conceallevel = 0

        -- Remap diff highlights per window role (suffixes name Sf* groups in
        -- sf-monokai). 2-way: a = old, b = new. DiffTextAdd marks text present on
        -- only one side of a changed line — on the old window that's *deleted*
        -- text, so it remaps to the delete color too. Merge tool (diff3/diff4):
        -- a = OURS, c = THEIRS; the result (b) and base (d) windows keep the
        -- neutral fallback colors.
        local role = {
          diff2 = { a = "Delete", b = "Add" },
          diff3 = { a = "Ours", c = "Theirs" },
          diff4 = { a = "Ours", c = "Theirs" },
        }
        local layout = ctx.layout_name:match("^diff%d")

        -- Merge-tool panes: diffview's default winbar puts the role label
        -- first and the full path last, with no %< marker — so vim's
        -- truncate-from-the-start behavior eats the label in narrow 3-way
        -- splits, leaving just a path tail. Use fixed role labels instead.
        if layout == "diff3" or layout == "diff4" then
          local winbar = {
            a = " OURS (current changes)",
            b = " RESULT — edit & save this",
            c = " THEIRS (incoming changes)",
            d = " BASE (common ancestor)",
          }
          vim.wo[winid].winbar = winbar[ctx.symbol]
        end

        local suffix = role[layout] and role[layout][ctx.symbol]
        if not suffix then
          return
        end
        local override = ("DiffText:SfDiffText%s,DiffTextAdd:SfDiffText%s,DiffChange:SfDiffChange%s")
          :format(suffix, suffix, suffix)
        local cur = vim.api.nvim_get_option_value("winhighlight", { win = winid })
        local new = cur == "" and override or (cur .. "," .. override)
        vim.api.nvim_set_option_value("winhighlight", new, { win = winid })
      end,
    },
    keymaps = {
      view = {
        { "n", "<leader>e", "<Cmd>DiffviewToggleFiles<CR>", { desc = "Toggle file panel" } },
        { "n", "<leader>b", false },
      },
      file_panel = {
        { "n", "<leader>e", "<Cmd>DiffviewToggleFiles<CR>", { desc = "Toggle file panel" } },
        { "n", "<leader>b", false },
      },
      file_history_panel = {
        { "n", "<leader>e", "<Cmd>DiffviewToggleFiles<CR>", { desc = "Toggle file panel" } },
        { "n", "<leader>b", false },
      },
    },
  },
}
