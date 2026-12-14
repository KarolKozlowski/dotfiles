-- lazy.nvim plugin specs, replacing the pathogen bundles from .vim/bundle
return {
  { "tpope/vim-fugitive" },

  {
    "Mofiqul/dracula.nvim",
    lazy = false,
    priority = 1000,
    opts = {
      transparent_bg = true, -- use the terminal's own background instead of dracula's
    },
    config = function(_, opts)
      require("dracula").setup(opts)
      vim.cmd.colorscheme("dracula")

      -- Match CursorLine background to your tmux background color
      vim.api.nvim_set_hl(0, "CursorLine", { bg = "#1E1E1E" })
    end,
  },

  {
    "nvim-lualine/lualine.nvim",
    opts = {},
  },

  {
    "nvim-treesitter/nvim-treesitter",
    branch = "master",
    build = ":TSUpdate",
    lazy = false,
    cond = vim.fn.has("nvim-0.9") == 1,
    config = function()
      require("nvim-treesitter.configs").setup({
        ensure_installed = {
          "bash",
          "c",
          "lua",
          "markdown",
          "markdown_inline",
          "python",
          "vim",
          "vimdoc",
          "yaml",
        },
        auto_install = true,
        highlight = { enable = true },
        indent = { enable = true },
      })
    end,
  },

  -- replaces syntastic; configure linters/formatters per filetype as needed
  {
    "mfussenegger/nvim-lint",
    event = "BufWritePost", -- lazy.nvim runs the autocmd below for us
    opts = {
      linters_by_ft = {
        python = { "flake8" },
      },
    },
    config = function(_, opts)
      require("lint").linters_by_ft = opts.linters_by_ft
      vim.api.nvim_create_autocmd("BufWritePost", {
        callback = function()
          require("lint").try_lint()
        end,
      })
    end,
  },
}
