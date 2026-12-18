return {
  {
    "mason-org/mason.nvim",
    opts = { ensure_installed = { "deno" } },
  },

  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        denols = {
          root_dir = function(bufnr, on_dir)
            local root = vim.fs.root(bufnr, { "deno.json", "deno.jsonc" })
            if root then on_dir(root) end
          end,
        },
        vtsls = {
          root_dir = function(bufnr, on_dir)
            local deno_root = vim.fs.root(bufnr, { "deno.json", "deno.jsonc" })
            if deno_root then return end
            local root = vim.fs.root(bufnr, { "tsconfig.json", "package.json", "jsconfig.json" })
            if root then on_dir(root) end
          end,
        },
      },
    },
  },
}
