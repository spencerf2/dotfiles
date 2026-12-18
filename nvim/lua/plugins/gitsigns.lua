return {
  "lewis6991/gitsigns.nvim",
  opts = function(_, opts)
    local original_on_attach = opts.on_attach
    opts.on_attach = function(buffer)
      if original_on_attach then
        original_on_attach(buffer)
      end
      local gs = require("gitsigns")
      vim.keymap.set("n", "]h", function()
        if vim.wo.diff then
          vim.cmd.normal({ "]c", bang = true })
        else
          gs.nav_hunk("next", { target = "all" })
        end
      end, { buffer = buffer, desc = "Next Hunk (staged + unstaged)" })
      vim.keymap.set("n", "[h", function()
        if vim.wo.diff then
          vim.cmd.normal({ "[c", bang = true })
        else
          gs.nav_hunk("prev", { target = "all" })
        end
      end, { buffer = buffer, desc = "Prev Hunk (staged + unstaged)" })
    end
  end,
}
