return {
  "lewis6991/satellite.nvim",
  event = "VeryLazy",
  opts = {
    handlers = {
      gitsigns = {
        signs = {
          add = "▎",
          change = "▎",
          delete = "▁",
        },
      },
    },
  },
}
