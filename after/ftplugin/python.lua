local function map(lhs, rhs, desc)
  vim.keymap.set("n", lhs, rhs, { buffer = true, desc = desc })
end

vim.opt_local.smartindent = false

map("<leader>cv", "<cmd>VenvSelect<cr>", "Select VirtualEnv")

map("<leader>oo", function()
  require("utils.python").run_current_file_task()
end, "Run Python file")

map("<leader>oa", function()
  vim.ui.input({ prompt = "Arguments: " }, function(input)
    if input == nil then
      return
    end

    local args = require("dap.utils").splitstr(input)
    require("utils.python").run_current_file_task(args)
  end)
end, "Run Python file with arguments")

map("<leader>ot", function()
  require("utils.python").run_nearest_test_task()
end, "Run nearest Python test")

map("<leader>oT", function()
  require("utils.python").run_test_file_task()
end, "Run Python test file")

map("<leader>oA", function()
  require("utils.python").run_all_tests_task()
end, "Run all Python tests")
