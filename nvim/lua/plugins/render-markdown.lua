return {
  "MeanderingProgrammer/render-markdown.nvim",
  opts = {
    -- conceallevel the plugin force-applies on every update to windows it
    -- isn't rendering (diff windows, insert/visual mode) — window-local
    -- values set elsewhere can't stick, so this is the only lever. 0 keeps
    -- markup literal in those windows.
    win_options = {
      conceallevel = { default = 0 },
    },
  },
}
