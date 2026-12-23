return {
  -- treesitter: syntax highlighting for Nim
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      vim.list_extend(opts.ensure_installed, { "nim", "nim_format_string" })
    end,
  },

  -- lsp: nimlangserver
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        nim_langserver = {},
      },
    },
  },
}
