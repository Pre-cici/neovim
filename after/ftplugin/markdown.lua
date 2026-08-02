local function map(lhs, rhs, desc)
  vim.keymap.set("x", lhs, rhs, { buffer = true, silent = true, desc = desc })
end

local function transform_selection(transform)
  local first = vim.fn.line("'<") - 1
  local last = vim.fn.line("'>")
  local lines = vim.api.nvim_buf_get_lines(0, first, last, false)

  for i, line in ipairs(lines) do
    lines[i] = transform(line)
  end

  vim.api.nvim_buf_set_lines(0, first, last, false, lines)
  vim.cmd("normal! gv")
end

local function add_list_prefix(prefix)
  transform_selection(function(line)
    local indent, content = line:match("^(%s*)(.*)$")
    return indent .. prefix .. content
  end)
end

map("<leader>ml", function()
  add_list_prefix("- ")
end, "Markdown: convert selection to unordered list")

map("<leader>mo", function()
  add_list_prefix("1. ")
end, "Markdown: convert selection to ordered list")

map("<leader>mL", function()
  transform_selection(function(line)
    return (line:gsub("^(%s*)[-*+]%s+", "%1", 1))
  end)
end, "Markdown: remove unordered list prefix")

map("<leader>mt", "<cmd>Checkmate create<cr>", "Markdown: convert selection to TODO")
