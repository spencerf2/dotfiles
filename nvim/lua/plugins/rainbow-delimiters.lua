return {
  {
    "HiPhish/rainbow-delimiters.nvim",
    init = function()
      -- Outermost pair first. The groups are defined in colors/sf-monokai.lua.
      vim.g.rainbow_delimiters = {
        highlight = {
          "RainbowDelimiterRed",
          "RainbowDelimiterOrange",
          "RainbowDelimiterYellow",
          "RainbowDelimiterGreen",
          "RainbowDelimiterCyan",
          "RainbowDelimiterViolet",
        },
      }
    end,
  },
}
