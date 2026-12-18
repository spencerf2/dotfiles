return {
  "folke/snacks.nvim",
  opts = {
    picker = {
      sources = {
        grep = {
          matcher = { sort_empty = true },
          sort = { fields = { "file", "idx" } },
        },
        explorer = {
          hidden = true,
          ignored = true,
        },
      },
    },
  },
}
