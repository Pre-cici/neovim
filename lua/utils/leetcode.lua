local M = {}

function M.keep_single_tab(question)
  vim.schedule(function()
    if not (question.winid and vim.api.nvim_win_is_valid(question.winid)) then
      return
    end

    local question_tab = vim.api.nvim_win_get_tabpage(question.winid)
    local state = _G._Lc_state
    local menu = state and state.menu
    if menu and menu.winid and vim.api.nvim_win_is_valid(menu.winid) then
      local menu_tab = vim.api.nvim_win_get_tabpage(menu.winid)
      if menu_tab ~= question_tab then
        vim.api.nvim_win_close(menu.winid, true)
      end
    end

    for _, other in ipairs(state and state.questions or {}) do
      if other ~= question and other.winid and vim.api.nvim_win_is_valid(other.winid) then
        other:unmount()
      end
    end
  end)
end

function M.open_menu()
  local question = require("leetcode.utils").curr_question()
  require("leetcode.command").menu()

  if question then
    vim.schedule(function()
      if question.winid and vim.api.nvim_win_is_valid(question.winid) then
        question:unmount()
      end
    end)
  end
end

return M
