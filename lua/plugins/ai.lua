return {
  {
    "NickvanDyke/opencode.nvim",
    branch = "main", -- OpenCode V2 API (stable v1 tags target OpenCode V1).
    event = "VeryLazy",
    dependencies = {
      ---@module 'snacks' <- Loads `snacks.nvim` types for configuration intellisense.
      { "folke/snacks.nvim" },
    },
    config = function()
      local opencode_utils = require("utils.opencode")
      local opencode_width = function()
        return math.floor(vim.o.columns * 0.45)
      end

      -- Pinned OpenCode session per (tabpage, cwd): `<leader>ac` opens the TUI on it.
      -- API sends always target the latest updated session (plugin behavior); see <leader>ai.
      local pinned = {}

      local opencode_session = {
        get = function(tab, cwd)
          return pinned[tab .. "|" .. cwd]
        end,
        set = function(tab, cwd, session_id)
          local key = tab .. "|" .. cwd
          if session_id then
            pinned[key] = session_id
          else
            pinned[key] = nil
          end
        end,
      }

      vim.api.nvim_create_augroup("opencode_user", { clear = true })
      vim.api.nvim_create_autocmd("TabClosed", {
        group = "opencode_user",
        callback = function(args)
          local prefix = args.file .. "|"
          for key in pairs(pinned) do
            if key:sub(1, #prefix) == prefix then
              pinned[key] = nil
            end
          end
        end,
      })

      -- Match the directory used by opencode.nvim's session resolution.
      -- Pinned: `opencode -s <id>` opens the TUI on that session.
      -- Unpinned: `-c` resumes the most recently used session for the directory,
      -- so every fresh open lands where you left off (a project with no sessions
      -- just starts a new one).
      local function opencode_cmd_for(pinned_id)
        local dir = vim.fn.shellescape(vim.fn.getcwd())
        if pinned_id then
          return "opencode -s " .. vim.fn.shellescape(pinned_id) .. " " .. dir
        end
        return "opencode -c " .. dir
      end

      local function opencode_cmd()
        return opencode_cmd_for(opencode_session.get(vim.api.nvim_get_current_tabpage(), vim.fn.getcwd()))
      end

      ---@type opencode.Opts
      vim.g.opencode_opts = {
        server = {
          start = function()
            if opencode_utils.tmux_available() then
              opencode_utils.open_tmux_pane(opencode_cmd())
            else
              opencode_utils.open_builtin_terminal(opencode_cmd(), opencode_width)
            end
          end,
        },
        events = {
          reload = {
            enabled = true,
          },
          permissions = {
            enabled = false,
            edits = {
              enabled = false,
            },
          },
        },
      }

      vim.api.nvim_create_autocmd("ExitPre", {
        callback = function()
          if opencode_utils.tmux_available() then
            opencode_utils.close_tmux_pane()
          end
        end,
      })

      vim.api.nvim_create_user_command("OpencodeStop", function()
        if opencode_utils.tmux_available() then
          opencode_utils.close_tmux_pane(vim.fn.getcwd())
        else
          opencode_utils.close_builtin_terminal()
        end
      end, { desc = "Close OpenCode TUI (keep shared service running)" })

      -- Required for `opts.events.reload`.
      vim.o.autoread = true

      local function ask_with_draft(default)
        local cwd = vim.fn.getcwd()
        require("opencode.server.discovery")
          .get()
          :next(function(server)
            local context = require("opencode.context").new(server)
            return require("opencode.ui.ask").ask(default, context):next(function(input)
              context:clear()
              if not input:find("%S") then
                return
              end
              if vim.fn.getcwd() ~= cwd then
                return require("opencode.promise").reject("OpenCode directory changed; reopen the prompt.")
              end
              local text = context:render(input).output:plaintext()
              opencode_utils.submit_with_draft(opencode_cmd(), opencode_width, text)
            end)
          end)
          :catch(function(err)
            if err then
              vim.notify(err, vim.log.levels.ERROR, { title = "opencode" })
            end
          end)
      end

      vim.keymap.set({ "n", "x" }, "<leader>aa", function()
        ask_with_draft("@this: ")
      end, { desc = "Ask opencode @this…" })

      vim.keymap.set({ "n", "x" }, "<leader>ap", function()
        ask_with_draft("")
      end, { desc = "Ask opencode…" })

      vim.keymap.set({ "n", "x" }, "<leader>as", function()
        local tab = vim.api.nvim_get_current_tabpage()
        local cwd = vim.fn.getcwd()
        require("opencode.server.discovery")
          .get()
          :next(function(server)
            if vim.api.nvim_get_current_tabpage() ~= tab or vim.fn.getcwd() ~= cwd then
              return require("opencode.promise").reject(
                "OpenCode directory changed; retry <leader>as in the target tab."
              )
            end
            return server:get_sessions():next(function(sessions)
              local current = opencode_session.get(tab, cwd)
              local history = {}
              for _, session in ipairs(sessions) do
                if not (session.time and session.time.archived) then
                  table.insert(history, session)
                end
              end
              table.sort(history, function(a, b)
                return (a.time and a.time.updated or 0) > (b.time and b.time.updated or 0)
              end)

              if #history == 0 and current == nil then
                return require("opencode.promise").reject(
                  "No OpenCode session found for `" .. cwd .. "`. Start one in the TUI."
                )
              end

              local choices = { { id = false, title = "Auto (latest updated session)" } }
              vim.list_extend(choices, history)
              return require("opencode.promise.ui")
                .select(choices, {
                  prompt = "Select OpenCode session for " .. cwd .. ":",
                  format_item = function(session)
                    return ((session.id or nil) == current and "● " or "  ")
                      .. session.title
                      .. (session.id and " (" .. session.id .. ")" or "")
                  end,
                })
                :next(function(session)
                  if not vim.api.nvim_tabpage_is_valid(tab) then
                    return
                  end
                  local previous = opencode_session.get(tab, cwd)
                  local pinned_id = session.id or nil
                  if previous == pinned_id then
                    return
                  end
                  opencode_session.set(tab, cwd, pinned_id)

                  -- Follow the pin in place: the nvim-bridge opencode plugin's
                  -- server part broadcasts `rpc.nvim-bridge.navigated`, and its
                  -- TUI part navigates the running TUI without a relaunch.
                  local function bridge_select(target_id)
                    server
                      :request("/api/rpc/nvim-bridge/select", "POST", { input = { sessionID = target_id } })
                      :catch(function() end)
                  end

                  if pinned_id then
                    vim.notify("Pinned TUI to session: " .. session.title, vim.log.levels.INFO, { title = "opencode" })
                    bridge_select(pinned_id)
                  else
                    vim.notify("TUI session unpinned (auto)", vim.log.levels.INFO, { title = "opencode" })
                    server
                      :resolve_session()
                      :next(function(auto_session)
                        bridge_select(auto_session.id)
                      end)
                      :catch(function() end)
                  end
                end)
            end)
          end)
          :catch(function(err)
            if err then
              vim.notify(err, vim.log.levels.ERROR, { title = "opencode" })
            end
          end)
      end, { desc = "Select OpenCode session" })

      vim.keymap.set("n", "<leader>ai", function()
        local cwd = vim.fn.getcwd()
        local tab = vim.api.nvim_get_current_tabpage()
        require("opencode.server.discovery")
          .get()
          :next(function(server)
            return server:resolve_session():next(function(api_session)
              local pinned_id = opencode_session.get(tab, cwd)
              local tui_line = pinned_id and ("TUI: " .. pinned_id .. " (pinned)")
                or "TUI: auto (latest updated session)"
              vim.notify(
                ("Service: %s\n%s\nAPI: %s"):format(server.url, tui_line, api_session.title or api_session.id),
                vim.log.levels.INFO,
                { title = "OpenCode target" }
              )
            end)
          end)
          :catch(function(err)
            if err then
              vim.notify(err, vim.log.levels.ERROR, { title = "opencode" })
            end
          end)
      end, { desc = "Show OpenCode target session" })

      vim.keymap.set({ "n", "x" }, "<leader>ax", function()
        require("opencode").select()
      end, { desc = "Execute opencode action…" })

      vim.keymap.set("n", "<leader>ac", function()
        if opencode_utils.tmux_available() then
          opencode_utils.toggle_tmux_pane(opencode_cmd())
        else
          opencode_utils.toggle_builtin_terminal(opencode_cmd(), opencode_width)
        end

        require("opencode.server.discovery").get():catch(function(err)
          if err then
            vim.notify(err, vim.log.levels.ERROR, { title = "opencode" })
          end
        end)
      end, { desc = "Toggle opencode" })

      local function send_range(kind)
        local from = vim.api.nvim_buf_get_mark(0, "[")
        local to = vim.api.nvim_buf_get_mark(0, "]")
        if from[1] > to[1] or (from[1] == to[1] and from[2] > to[2]) then
          from, to = to, from
        end
        opencode_utils.append_context(opencode_cmd(), opencode_width, {
          buf = vim.api.nvim_get_current_buf(),
          from = kind == "line" and { from[1] } or { from[1], from[2] + 1 },
          to = kind == "line" and { to[1] } or { to[1], to[2] + 1 },
        })
      end

      local function send_visual_selection()
        local kind = vim.fn.mode() == "V" and "line" or "char"
        local from = vim.fn.getpos("v")
        local to = vim.fn.getpos(".")
        local buf = vim.api.nvim_get_current_buf()
        if from[2] > to[2] or (from[2] == to[2] and from[3] > to[3]) then
          from, to = to, from
        end
        vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
        opencode_utils.append_context(opencode_cmd(), opencode_width, {
          buf = buf,
          from = kind == "line" and { from[2] } or { from[2], from[3] },
          to = kind == "line" and { to[2] } or { to[2], to[3] },
        })
      end

      vim.keymap.set("n", "go", function()
        _G.opencode_draft_operator = send_range
        vim.o.operatorfunc = "v:lua.opencode_draft_operator"
        return "g@_"
      end, { desc = "Add line to OpenCode draft", expr = true })
      vim.keymap.set("x", "go", send_visual_selection, { desc = "Add selection to OpenCode draft" })
    end,
  },
}
