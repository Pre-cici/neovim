-- lua/config/autocmds.lua

local function augroup(name)
  return vim.api.nvim_create_augroup("user_" .. name, { clear = true })
end

-- Use Rime's ASCII mode in Normal mode and in Neovim's built-in terminal.
local squirrel = "/Library/Input Methods/Squirrel.app/Contents/MacOS/Squirrel"
if vim.fn.has("mac") == 1 and vim.fn.executable(squirrel) == 1 then
  local group = augroup("rime_normal_mode")
  local pending
  local focused = true

  local function wants_ascii()
    local mode = vim.api.nvim_get_mode().mode
    return focused and #vim.api.nvim_list_uis() > 0 and (mode == "n" or mode == "t" or mode == "nt")
  end

  local function use_ascii_if_needed()
    if pending or not wants_ascii() then
      return
    end
    local request = {}
    pending = request
    vim.system(
      { squirrel, "--getascii" },
      { text = true, timeout = 750 },
      vim.schedule_wrap(function(result)
        if pending ~= request then
          return
        end
        pending = nil
        if result.code == 0 and vim.trim(result.stdout or "") == "nascii" and wants_ascii() then
          vim.system({ squirrel, "--ascii" }, { stdout = false, stderr = false }, function() end)
        end
      end)
    )
  end

  vim.api.nvim_create_autocmd("ModeChanged", {
    group = group,
    pattern = { "*:n", "*:t", "*:nt" },
    callback = use_ascii_if_needed,
    desc = "Switch Rime to ASCII on entering Normal or Terminal mode",
  })
  vim.api.nvim_create_autocmd("FocusGained", {
    group = group,
    callback = function()
      focused = true
      use_ascii_if_needed()
    end,
    desc = "Switch Rime to ASCII when returning to Normal or Terminal mode",
  })
  vim.api.nvim_create_autocmd("FocusLost", {
    group = group,
    callback = function()
      focused = false
      pending = nil
    end,
    desc = "Ignore pending Rime checks after leaving Neovim",
  })
end

-- Reload files changed outside of Neovim (e.g. by OpenCode or git).
-- BufEnter covers switching buffers, InsertLeave covers leaving insert mode,
-- and CursorHold re-checks after `updatetime` idle in Normal mode, so edits
-- to the file on screen appear without switching away. :checktime only
-- inspects buffers shown in a window; hidden buffers refresh when displayed.
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "InsertLeave", "CursorHold", "TermClose", "TermLeave" }, {
  group = augroup("checktime"),
  callback = function()
    if vim.bo.buftype ~= "nofile" then
      -- checktime is a no-op while autocommands run (buffer is locked);
      -- defer it until the event completes, like opencode.nvim's reload does.
      vim.schedule(function()
        vim.cmd("checktime")
      end)
    end
  end,
  desc = "Check if file changed outside of Neovim",
})

-- Highlight on yank
vim.api.nvim_create_autocmd("TextYankPost", {
  group = augroup("highlight_yank"),
  callback = function()
    (vim.hl or vim.highlight).on_yank()
  end,
  desc = "Briefly highlight yanked text",
})

-- Resize splits when the terminal window is resized
vim.api.nvim_create_autocmd("VimResized", {
  group = augroup("resize_splits"),
  callback = function()
    local current_tab = vim.fn.tabpagenr()
    vim.cmd("tabdo wincmd =")
    vim.cmd("tabnext " .. current_tab)
  end,
  desc = "Equalize splits on resize",
})

-- Go to last cursor position when opening a file
vim.api.nvim_create_autocmd("BufReadPost", {
  group = augroup("last_loc"),
  callback = function(event)
    local exclude = { "gitcommit" }
    local buf = event.buf

    if vim.tbl_contains(exclude, vim.bo[buf].filetype) or vim.b[buf].user_last_loc then
      return
    end
    vim.b[buf].user_last_loc = true

    local mark = vim.api.nvim_buf_get_mark(buf, '"')
    local lcount = vim.api.nvim_buf_line_count(buf)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
  desc = "Restore last cursor position",
})

-- Close certain filetypes with q
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("close_with_q"),
  pattern = {
    "PlenaryTestPopup",
    "checkhealth",
    "dbout",
    "gitsigns-blame",
    "grug-far",
    "help",
    "lspinfo",
    "neotest-output",
    "neotest-output-panel",
    "neotest-summary",
    "notify",
    "qf",
    "spectre_panel",
    "startuptime",
    "tsplayground",
    "man",
    "msg",
  },
  callback = function(event)
    vim.bo[event.buf].buflisted = false
    vim.keymap.set("n", "q", function()
      vim.cmd("close")
      pcall(vim.api.nvim_buf_delete, event.buf, { force = true })
    end, { buffer = event.buf, silent = true, desc = "Quit buffer" })
  end,
  desc = "Map q to close for temporary buffers",
})

-- Wrap + spell for text-like filetypes
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("wrap_spell"),
  pattern = { "text", "plaintex", "typst", "gitcommit", "markdown" },
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.linebreak = true
    vim.opt_local.spell = true
  end,
  desc = "Enable wrap and spell for text filetypes",
})

-- Fix conceallevel for json files
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("json_conceal"),
  pattern = { "json", "jsonc", "json5" },
  callback = function()
    vim.opt_local.conceallevel = 0
  end,
  desc = "Disable conceal in json",
})

-- Auto-create parent directories on save
vim.api.nvim_create_autocmd("BufWritePre", {
  group = augroup("auto_create_dir"),
  callback = function(event)
    -- Skip URLs like "scheme://"
    if event.match:match("^%w%w+:[\\/][\\/]") then
      return
    end
    local file = (vim.uv or vim.loop).fs_realpath(event.match) or event.match
    vim.fn.mkdir(vim.fn.fnamemodify(file, ":p:h"), "p")
  end,
  desc = "Create missing parent directories before saving",
})

-- Quit Neovim if only sidebar windows remain
vim.api.nvim_create_autocmd("BufEnter", {
  group = augroup("auto_quit_sidebars"),
  callback = function()
    local wins = vim.api.nvim_tabpage_list_wins(0)
    -- neo-tree handles if there is only a single window left
    if #wins == 1 and vim.bo[vim.api.nvim_win_get_buf(wins[1])].filetype ~= "aerial" then
      return
    end
    local sidebar_fts = { aerial = true, ["neo-tree"] = true }
    for _, winid in ipairs(wins) do
      if vim.api.nvim_win_is_valid(winid) then
        local bufnr = vim.api.nvim_win_get_buf(winid)
        local filetype = vim.bo[bufnr].filetype
        -- If any visible windows are not sidebars, early return
        if not sidebar_fts[filetype] then
          return
          -- If the visible window is a sidebar
        else
          -- only count filetypes once, so remove a found sidebar from the detection
          sidebar_fts[filetype] = nil
        end
      end
    end
    if #vim.api.nvim_list_tabpages() > 1 then
      vim.cmd.tabclose()
    else
      vim.cmd.qall()
    end
  end,
  desc = "Quit when only sidebar windows remain",
})
