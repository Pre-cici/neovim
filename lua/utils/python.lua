local M = {}

local overseer = require("utils.overseer")
local root_utils = require("utils.root")

function M.active_python(bufnr)
  local ok, venv_selector = pcall(require, "venv-selector")
  if ok then
    local python = venv_selector.python()
    if python and python ~= "" and vim.fn.executable(python) == 1 then
      return python
    end
  end

  local root = M.project_root(bufnr)
  local project_python = root and vim.fs.joinpath(root, ".venv", "bin", "python")
  if project_python and vim.fn.executable(project_python) == 1 then
    return project_python
  end

  for _, env in ipairs({ "VIRTUAL_ENV", "CONDA_PREFIX" }) do
    local prefix = vim.env[env]
    local env_python = prefix and vim.fs.joinpath(prefix, "bin", "python")
    if env_python and vim.fn.executable(env_python) == 1 then
      return env_python
    end
  end

  local python = vim.fn.exepath("python3")
  if python ~= "" then
    return python
  end
  return "python3"
end

local function current_file()
  return vim.api.nvim_buf_get_name(0)
end

local function saved_current_file()
  local file = current_file()
  if file == "" then
    vim.notify("Save the current Python buffer first", vim.log.levels.WARN)
    return nil
  end

  if vim.bo.modified then
    vim.cmd.write()
  end

  return file
end

local function is_test_name(name)
  return name and name:match("^test_")
end

local function nearest_pytest_target(bufnr)
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, cursor_line, false)
  local stack = {}

  for linenr, line in ipairs(lines) do
    local indent, kind, name = line:match("^(%s*)(class)%s+([%w_]+)")
    if not kind then
      indent, kind, name = line:match("^(%s*)(def)%s+([%w_]+)")
    end

    if kind and name then
      local width = #indent
      while #stack > 0 and stack[#stack].indent >= width do
        table.remove(stack)
      end

      if kind == "class" or is_test_name(name) then
        table.insert(stack, { indent = width, kind = kind, name = name, line = linenr })
      end
    end
  end

  local parts = {}
  for _, item in ipairs(stack) do
    if item.kind == "class" or is_test_name(item.name) then
      table.insert(parts, item.name)
    end
  end

  if #parts == 0 then
    return nil
  end

  return table.concat(parts, "::")
end

function M.project_root(bufnr)
  return root_utils.python_root(bufnr)
end

function M.prepend_env(name, value)
  local sep = ":"
  local cur = vim.env[name] or ""
  if cur == "" then
    vim.env[name] = value
    return
  end
  for entry in string.gmatch(cur, "([^" .. sep .. "]+)") do
    if entry == value then
      return
    end
  end
  vim.env[name] = value .. sep .. cur
end

-- function M.ensure_pythonpath_autocmd()
--   vim.api.nvim_create_autocmd({ 'BufEnter', 'BufWinEnter' }, {
--     group = vim.api.nvim_create_augroup('user_pythonpath_root', { clear = true }),
--     pattern = '*.py',
--     callback = function(event)
--       M.prepend_env('PYTHONPATH', M.project_root(event.buf))
--     end,
--   })
-- end

function M.run_current_file_task(args)
  local file = saved_current_file()
  if not file then
    return
  end

  local root = M.project_root(0)
  local pythonpath = vim.env.PYTHONPATH
  local command_args = { file }
  vim.list_extend(command_args, args or {})

  overseer.run({
    name = string.format("python %s", vim.fn.fnamemodify(file, ":t")),
    cmd = M.active_python(0),
    args = command_args,
    cwd = root,
    env = {
      PYTHONPATH = pythonpath and root .. ":" .. pythonpath or root,
      PYTHONUNBUFFERED = "1",
    },
    components = overseer.default_components(),
  }, {
    open_output = true,
    output_height = 10,
    close_key = "q",
  })
end

local function run_pytest(args, name)
  local root = M.project_root(0)
  local pythonpath = vim.env.PYTHONPATH
  local command_args = { "-m", "pytest" }
  vim.list_extend(command_args, args)

  overseer.run({
    name = name,
    cmd = M.active_python(0),
    args = command_args,
    cwd = root,
    env = {
      PYTHONPATH = pythonpath and root .. ":" .. pythonpath or root,
      PYTHONUNBUFFERED = "1",
    },
    components = overseer.default_components(),
  }, {
    open_output = true,
    output_height = 10,
    close_key = "q",
  })
end

function M.run_nearest_test_task()
  local file = saved_current_file()
  if not file then
    return
  end

  local target = nearest_pytest_target(0)
  if not target then
    return vim.notify("No pytest test found above the cursor", vim.log.levels.WARN)
  end

  run_pytest({ file .. "::" .. target }, "pytest nearest")
end

function M.run_test_file_task()
  local file = saved_current_file()
  if file then
    run_pytest({ file }, "pytest " .. vim.fn.fnamemodify(file, ":t"))
  end
end

function M.run_all_tests_task()
  run_pytest({}, "pytest all")
end

return M
