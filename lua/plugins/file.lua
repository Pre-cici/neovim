local root_utils = require 'utils.root'

return {
  {
    "stevearc/oil.nvim",
    event = "VimEnter",
    dependencies = {
      { "nvim-mini/mini.icons", opts = {} },
      -- "benomahony/oil-git.nvim",
      {
        "JezerM/oil-lsp-diagnostics.nvim",
        opts = {
          count = false,
          parent_dirs = false,
        },
      },
    },
    cmd = "Oil",
    keys = {
      { "<leader>e", "<cmd>Oil<CR>", desc = "Open Oil file explorer" },
    },
    opts = {
      default_file_explorer = true,
      win_options = {
        -- Oil buffers are named `oil://<dir>`; strip the scheme and shorten
        -- to `~`. `%{}` items evaluate in the drawn window's own context.
        winbar = "%{fnamemodify(substitute(bufname(''), '^oil://', '', ''), ':~')}",
      },
      -- stylua: ignore
      keymaps = {
        ['<C-l>'] = 'actions.select',
        ['<C-h>'] = 'actions.parent',
        ['L'] = 'actions.select',
        ['H'] = 'actions.parent',
        ['<BS>'] = 'actions.parent',
        ['q'] = 'actions.close',

        ['<leader>e'] = 'actions.close',
        ['<leader>r'] = 'actions.refresh',

        ['Y'] = 'actions.yank_entry', -- yank full path

        ["gp"] = "actions.preview",
        ["<A-p>"] = "actions.preview",
        ["."] = { "actions.toggle_hidden", mode = "n" },
        ["g\\"] = { "actions.toggle_trash", mode = "n" },
        ["gc"] = { "actions.open_cwd", mode = "n" },
        ["`"] = { "actions.tcd", mode = "n" }, -- different tab path
        ["~"] = {
          function()
            local oil = require("oil")
            local dir = oil.get_current_dir()
            if not dir then
              return
            end
            local root = root_utils.project_root(dir)
            -- 1) Change Neovim cwd to project root
            vim.cmd("cd " .. vim.fn.fnameescape(root))
            -- oil.open(root)
          end,
          desc = "Oil: go to project root",
          mode = "n",
        },

        ['gs'] = { 'actions.select', opts = { horizontal = true } },
        ['gv'] = { 'actions.select', opts = { vertical = true } },
        ['-'] = { 'actions.select', opts = { horizontal = true } },
        ['\\'] = { 'actions.select', opts = { vertical = true } },

        ['gt'] = { 'actions.select', opts = { tab = true } },

        ["gr"] = { "actions.change_sort", mode = "n" },

        ["gd"] = {
          desc = "Toggle file detail view",
          callback = function()
            detail = not detail
            if detail then
              require("oil").set_columns({ "icon", "permissions", "size", "mtime" })
            else
              require("oil").set_columns({ "icon" })
            end
          end,
        },

      },
    },
  },

  {
    "mikavilpas/yazi.nvim",
    cmd = "Yazi",
    keys = {
      { "<leader>y", "<cmd>Yazi<CR>", desc = "Open Yazi file manager" },
    },
    opts = {
      open_for_directories = true,
      floating_window_scaling_factor = 0.9,
    },
  },
}
