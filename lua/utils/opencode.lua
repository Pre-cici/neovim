local M = {}

local builtin_terminals = {}
local tmux_panes = {}
local pending_drafts = {}
local draft_token = vim.base64.encode(assert(vim.uv.random(16)))

local function snacks_terminal_opts(width)
  return {
    env = { NVIM_OPENCODE_BRIDGE = draft_token },
    win = {
      position = "right",
      width = width(),
      enter = false,
    },
  }
end

local function notify_error(message)
  vim.notify(message, vim.log.levels.ERROR, { title = "opencode" })
end

function M.tmux_available()
  return vim.env.TMUX ~= nil and vim.env.TMUX ~= ""
end

local function builtin_job(terminal)
  if terminal and terminal.buf and vim.api.nvim_buf_is_valid(terminal.buf) then
    local job = vim.b[terminal.buf].terminal_job_id
    if job and vim.fn.jobwait({ job }, 0)[1] == -1 then
      return job
    end
  end
end

function M.open_builtin_terminal(cmd, width)
  -- The launch command can change after an in-place session switch.
  local cwd = vim.fn.getcwd()
  local terminal = builtin_terminals[cwd]
  if builtin_job(terminal) then
    return terminal
  end
  if terminal then
    terminal:close()
  end
  terminal = require("snacks.terminal").open(cmd, snacks_terminal_opts(width))
  builtin_terminals[cwd] = terminal
  return terminal
end

function M.close_builtin_terminal()
  local cwd = vim.fn.getcwd()
  local terminal = builtin_terminals[cwd]
  if terminal then
    terminal:close()
    builtin_terminals[cwd] = nil
  end
end

function M.toggle_builtin_terminal(cmd, width)
  local terminal = builtin_terminals[vim.fn.getcwd()]
  if builtin_job(terminal) then
    terminal:toggle()
  else
    M.open_builtin_terminal(cmd, width)
  end
end

local function find_tmux_pane(cwd)
  local tmux_pane_id = tmux_panes[cwd]
  if not tmux_pane_id then
    return
  end

  local result = vim
    .system({ "tmux", "display-message", "-p", "-t", tmux_pane_id, "#{pane_dead}" }, { text = true })
    :wait()
  if result.code == 0 and vim.trim(result.stdout or "") == "0" then
    return tmux_pane_id
  end

  tmux_panes[cwd] = nil
end

function M.open_tmux_pane(cmd)
  local cwd = vim.fn.getcwd()
  local pane = find_tmux_pane(cwd)
  if pane then
    return pane
  end

  local result = vim
    .system({
      "tmux",
      "split-window",
      "-h",
      "-d",
      "-P",
      "-F",
      "#{pane_id}",
      "-p",
      "35",
      "-c",
      cwd,
      "-e",
      "NVIM_OPENCODE_BRIDGE=" .. draft_token,
      cmd,
    }, { text = true })
    :wait()

  if result.code ~= 0 then
    notify_error(result.stderr ~= "" and result.stderr or "Failed to open tmux pane for opencode")
    return
  end

  local tmux_pane_id = vim.trim(result.stdout or "")
  tmux_panes[cwd] = tmux_pane_id
  local passthrough_result = vim
    .system({ "tmux", "set-option", "-p", "-t", tmux_pane_id, "allow-passthrough", "off" }, { text = true })
    :wait()
  if passthrough_result.code ~= 0 then
    notify_error(
      passthrough_result.stderr ~= "" and passthrough_result.stderr or "Failed to disable tmux passthrough for opencode"
    )
  end
  return tmux_pane_id
end

function M.close_tmux_pane(cwd)
  if not cwd then
    for _, directory in ipairs(vim.tbl_keys(tmux_panes)) do
      M.close_tmux_pane(directory)
    end
    return
  end
  local pane = find_tmux_pane(cwd)
  if pane then
    vim.system({ "tmux", "kill-pane", "-t", pane }, { text = true }):wait()
    tmux_panes[cwd] = nil
  end
end

function M.toggle_tmux_zoom()
  -- Zoom the editor to hide the sidebar; unzoom to show both panes again.
  local pane = vim.env.TMUX_PANE
  if not pane or pane == "" then
    notify_error("Cannot toggle OpenCode sidebar: TMUX_PANE is unavailable")
    return
  end
  local result = vim.system({ "tmux", "resize-pane", "-Z", "-t", pane }, { text = true }):wait()
  if result.code ~= 0 then
    notify_error(result.stderr ~= "" and result.stderr or "Failed to toggle tmux zoom for opencode")
  end
end

function M.toggle_tmux_pane(cmd)
  if find_tmux_pane(vim.fn.getcwd()) then
    M.toggle_tmux_zoom()
  else
    M.open_tmux_pane(cmd)
  end
end

local function append_when_ready(target, text, read_screen, send)
  local pending = pending_drafts[target]
  if pending then
    pending[#pending + 1] = text
    return
  end

  pending = { text }
  pending_drafts[target] = pending
  local deadline = vim.uv.now() + 10000
  local function check()
    local screen = read_screen()
    -- OpenCode V2 draws this border when its composer is mounted. A live PTY
    -- alone is too early: OpenTUI may still be starting or restoring a session.
    if screen and screen:find("\n%s*╹▀") then
      pending_drafts[target] = nil
      send(table.concat(pending))
    elseif screen and vim.uv.now() < deadline then
      vim.defer_fn(check, 100)
    else
      pending_drafts[target] = nil
      notify_error(screen and "OpenCode draft input did not become ready" or "OpenCode TUI exited before appending")
    end
  end
  check()
end

local function write_to_tui(cmd, width, text)
  if M.tmux_available() then
    local pane = M.open_tmux_pane(cmd)
    if not pane then
      return
    end
    append_when_ready(pane, text, function()
      local result = vim.system({ "tmux", "capture-pane", "-p", "-t", pane }, { text = true }):wait()
      return result.code == 0 and result.stdout or nil
    end, function(draft)
      local result = vim.system({ "tmux", "send-keys", "-t", pane, "-l", "--", draft }, { text = true }):wait()
      if result.code ~= 0 then
        notify_error("Failed to append to OpenCode pane: " .. vim.trim(result.stderr or ""))
      end
    end)
    return
  end

  local terminal = M.open_builtin_terminal(cmd, width)
  local job = builtin_job(terminal)
  if not job then
    notify_error("OpenCode TUI is not running")
    return
  end
  append_when_ready(job, text, function()
    if builtin_job(terminal) == job then
      return table.concat(vim.api.nvim_buf_get_lines(terminal.buf, 0, -1, false), "\n")
    end
  end, function(draft)
    vim.api.nvim_chan_send(job, draft)
  end)
end

-- Append a reference to the local TUI draft without submitting it.
function M.append_context(cmd, width, opts)
  local text = require("opencode").format(vim.tbl_extend("force", { rel = vim.fn.getcwd() }, opts))
  if not text or text == "" then
    notify_error("No file or selection to send to OpenCode")
    return
  end
  write_to_tui(cmd, width, text .. " ")
end

function M.submit_with_draft(cmd, width, text)
  -- The TUI bridge handles this paste on the same PTY that received `go`.
  write_to_tui(cmd, width, "\27[200~nvim-bridge-submit:" .. draft_token .. ":" .. vim.base64.encode(text) .. "\27[201~")
end

return M
