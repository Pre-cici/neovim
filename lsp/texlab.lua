---@type vim.lsp.Config
return {
  cmd = { "texlab" },
  filetypes = { "tex", "bib" },
  root_dir = function(bufnr, on_dir)
    local root = vim.fs.root(bufnr, { ".latexmkrc", "latexmkrc", "main.tex", ".git" })
    on_dir(root or vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr)))
  end,
}
