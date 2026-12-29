local root = vim.fs.dirname(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p"))
local grammar = root .. "/tree-sitter-cshl"
local source = grammar .. "/src/parser.c"
local cache = vim.fn.stdpath("cache") .. "/cshl/" .. vim.fn.sha256(root):sub(1, 12)
local parser = cache .. "/cshl.so"

vim.filetype.add({ extension = { cshl = "cshl" } })

-- The parser is optional: without it there's no highlighting, but the LSP
-- below still starts.
local function load_parser()
  -- src/ is generated (and gitignored): make it when it isn't there
  if vim.fn.filereadable(source) == 0 then
    if vim.fn.executable("tree-sitter") == 0 then
      return false, "tree-sitter-cshl/src is missing and the tree-sitter CLI isn't on PATH"
    end
    local gen = vim.system({ "tree-sitter", "generate" }, { cwd = grammar, text = true }):wait()
    if gen.code ~= 0 then return false, "tree-sitter generate failed:\n" .. gen.stderr end
  end
  -- build the parser when it's missing or older than its source
  if vim.fn.filereadable(parser) == 0 or vim.fn.getftime(parser) < vim.fn.getftime(source) then
    vim.fn.mkdir(cache, "p")
    local cc = vim.system({
      "cc", "-shared", "-fPIC", "-O2", "-I", grammar .. "/src",
      source, "-o", parser,
    }, { text = true }):wait()
    if cc.code ~= 0 then return false, "parser build failed:\n" .. cc.stderr end
  end
  local ok, err = pcall(vim.treesitter.language.add, "cshl", { path = parser })
  if not ok then return false, err end
  -- the repo's queries, over any older copies on the runtimepath
  for _, q in ipairs({ "highlights", "folds" }) do
    vim.treesitter.query.set("cshl", q,
      table.concat(vim.fn.readfile(grammar .. "/queries/" .. q .. ".scm"), "\n"))
  end
  return true
end

local has_parser, why = load_parser()
if not has_parser then
  vim.notify("CSHL highlighting off: " .. why, vim.log.levels.WARN)
end

-- cshl-lsp from `zig build`; it runs in root, where the compiler keeps .zig-cache
local lsp = root .. "/zig-out/bin/cshl-lsp"

local function start(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.bo[buf].filetype == "cshl" and name:sub(1, #root + 1) == root .. "/" then
    if has_parser then vim.treesitter.start(buf, "cshl") end
    if vim.fn.executable(lsp) == 1 then
      vim.lsp.start({ name = "cshl-lsp", cmd = { lsp }, cmd_cwd = root, root_dir = root }, { bufnr = buf })
    end
  end
end

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("CshlProjectHighlight", { clear = true }),
  pattern = "cshl",
  callback = function(args)
    start(args.buf)
    vim.cmd.set("commentstring=//%s")
  end,
})

for _, buf in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_loaded(buf) then start(buf) end
end
