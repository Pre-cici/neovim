return {
  {
    "linux-cultist/venv-selector.nvim",
    ft = "python",
    cmd = "VenvSelect",
    -- dependencies = { "michaelb/sniprun" },
    opts = {
      search = {
        mamba_envs = {
          command = "fd '/bin/python$' ~/.local/share/mamba/envs/ --full-path --color never --exclude pkgs",
        },
        homebrew_python = {
          command = "echo /opt/homebrew/bin/python3",
        },
      },
      options = {
        notify_user_on_venv_activation = true,
        set_environment_variables = true,
        activate_venv_in_terminal = true,
        log_level = "DEBUG",
      },
    },
    config = function(_, opts)
      -- local python_utils = require("utils.python")
      -- python_utils.ensure_pythonpath_autocmd()
      -- python_utils.prepend_env("PYTHONPATH", python_utils.project_root())

      local orig = vim.notify
      require("venv-selector").setup(opts)
      vim.notify = orig
    end,
  },


  {
    "stevearc/overseer.nvim",
    cmd = {
      "OverseerQuickAction",
      "OverseerRun",
      "OverseerRunCmd",
      "OverseerShell",
      "OverseerTaskAction",
      "OverseerToggle",
    },
    opts = {
      output = {
        preserve_output = true,
      },
      actions = {
        ["show output"] = {
          desc = "Show task output in the output panel",
          run = function(task)
            require("utils.overseer").show_output(task, {
              output_height = 10,
              close_key = "q",
            })
          end,
        },
      },
      task_list = {
        direction = "right",
        keymaps = {
          ["k"] = "keymap.prev_task",
          ["j"] = "keymap.next_task",
          ["o"] = {
            "keymap.run_action",
            opts = { action = "show output" },
            desc = "Show task output",
          },
        },
      },
    },
    keys = {
      { "<leader>ow", "<cmd>OverseerToggle<cr>", desc = "Task list" },
      {
        "<leader>ol",
        function()
          require("utils.overseer").restart_last()
        end,
        desc = "Restart last task",
      },
    },
    config = function(_, opts)
      require("overseer").setup(opts)
    end,
  },

  {
    "kawre/leetcode.nvim",
    cmd = "Leet",
    build = ":TSUpdate html", -- if you have `nvim-treesitter` installed
    dependencies = {
      "nvim-lua/plenary.nvim",
      "MunifTanjim/nui.nvim",
    },
    opts = {
      lang = "python3",

      hooks = {
        enter = {
          function()
            local leetcode = require("utils.leetcode")

            local function map(lhs, command, desc)
              vim.keymap.set("n", lhs, "<cmd>Leet " .. command .. "<cr>", {
                desc = desc,
              })
            end

            map("<leader>ll", "list", "LeetCode List")
            map("<leader>lr", "run", "LeetCode Run")
            map("<leader>ls", "submit", "LeetCode Submit")
            map("<leader>lc", "console", "LeetCode Console")
            map("<leader>lf", "info", "LeetCode Info")
            map("<leader>li", "inject", "LeetCode Inject")
            vim.keymap.set("n", "<leader>lm", leetcode.open_menu, { desc = "LeetCode Menu" })
          end,
        },
        question_enter = {
          require("utils.leetcode").keep_single_tab,
        },
      },

      cn = { -- leetcode.cn
        enabled = true, ---@type boolean
        translator = true, ---@type boolean
        translate_problems = true, ---@type boolean
      },

      injector = { ---@type table<lc.lang, lc.inject>
        ["python3"] = {
          imports = function()
            return { "from typing import List" }
          end,
        },
      },

    },
  },
}
