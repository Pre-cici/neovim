local M = {}

function M.show_output(task, opts)
  opts = opts or {}
  vim.schedule(function()
    local util = require('overseer.util')
    local bufnr = task:get_bufnr()
    if not bufnr then
      return
    end

    if opts.close_key then
      vim.keymap.set('n', opts.close_key, '<cmd>close<cr>', {
        buffer = bufnr,
        silent = true,
        desc = 'Close task output',
      })
    end

    local winid
    for _, candidate in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local win_bufnr = vim.api.nvim_win_get_buf(candidate)
      if vim.bo[win_bufnr].filetype == 'OverseerOutput' then
        winid = candidate
        break
      end
    end

    if winid and vim.api.nvim_win_get_buf(winid) ~= bufnr then
      vim.api.nvim_win_close(winid, true)
      winid = nil
    end

    if not winid then
      local current_win = vim.api.nvim_get_current_win()
      task:open_output(opts.output_direction or 'horizontal')
      winid = vim.fn.bufwinid(bufnr)
      if vim.api.nvim_win_is_valid(current_win) then
        vim.api.nvim_set_current_win(current_win)
      end
    else
      vim.api.nvim_win_call(winid, util.set_term_window_opts)
    end

    if winid ~= -1 and opts.output_height then
      vim.api.nvim_win_set_height(winid, opts.output_height)
      vim.wo[winid].winfixheight = true
    end

    if winid ~= -1 then
      util.scroll_to_end(winid)
    end
  end)
end

function M.default_components()
  return {
    -- 'display_duration',
    'on_exit_set_status',
    { 'on_output_quickfix', open_on_exit = 'failure' },
    'on_complete_notify',
  }
end

function M.run(task, opts)
  opts = opts or {}

  local overseer_task = require('overseer').new_task(task)
  if opts.open_output then
    overseer_task:subscribe('on_start', function(running_task)
      M.show_output(running_task, opts)
    end)
  end

  overseer_task:start()

  return overseer_task
end

function M.restart_last()
  local overseer = require('overseer')
  local task_list = require('overseer.task_list')
  local tasks = overseer.list_tasks({
    status = {
      overseer.STATUS.SUCCESS,
      overseer.STATUS.FAILURE,
      overseer.STATUS.CANCELED,
    },
    sort = task_list.sort_finished_recently,
  })

  if vim.tbl_isempty(tasks) then
    return vim.notify('No completed tasks found', vim.log.levels.WARN)
  end

  overseer.run_action(tasks[1], 'restart')
end

return M
