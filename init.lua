-- rift-drewgo-theme
--
-- My Neovim colors in rift. By default it just recolors rift's own
-- highlighting. Turn on `exact` and it has a headless Neovim do the
-- highlighting instead, so it matches Neovim exactly. See the README.
local M = {
  name = "rift-drewgo-theme",
  version = "0.2.0",
  api_level = 1,
  options = {
    styles = { type = "table", default = {}, desc = "Overrides for single groups, e.g. { comment = { italic = true } }" },
    exact = { type = "boolean", default = false, desc = "Have a headless Neovim do the highlighting" },
    nvim = { type = "string", default = "nvim", desc = "Neovim executable (exact mode)" },
    max_bytes = { type = "integer", default = 300000, desc = "Bigger files just get the plain colors (exact mode)" },
    nvim_init = { type = "string", default = "", desc = "Extra Lua for the headless Neovim (exact mode)" },
    cache_dir = { type = "string", default = "", desc = "Scratch files for exact mode; \"\" means %TEMP%/rift-drewgo-theme" },
  },
}

local NORMAL = "#EBDBB2"

-- Same layout as `code_colors` in my Neovim config.
M.colors = {
  ["#ff922f"] = { -- Keyword, Statement, PreProc
    "keyword", "keyword.conditional", "keyword.coroutine", "keyword.debug",
    "keyword.exception", "keyword.function", "keyword.import", "keyword.modifier",
    "keyword.operator", "keyword.repeat", "keyword.return", "keyword.type",
    "conditional", "repeat", "storageclass", "type.qualifier", "preproc",
    "include", "import", "label", "attribute",
  },
  ["#8ec07c"] = { -- Function
    "function", "function.builtin", "function.call", "function.macro",
    "function.method", "function.method.builtin", "function.special",
    "method", "method.call",
  },
  ["#fabd2f"] = { "type", "type.builtin" }, -- Type
  ["#b8bb26"] = { "string", "character" }, -- String, Character
  ["#d3869b"] = { -- Number, Boolean, Constant
    "number", "number.float", "float", "boolean", "constant",
  },
  ["#83a598"] = { -- Special, @module, @constant.builtin, @variable.builtin
    "module", "module.builtin", "namespace", "constant.builtin",
    "variable.builtin", "builtin", "constructor", "escape", "string.escape",
    "string.special", "string.special.key", "string.special.regex",
    "string.special.symbol", "punctuation.special", "tag", "tag.delimiter",
    "tag.error", "text.literal",
  },
  ["#928374"] = { "comment", "comment.documentation" }, -- Comment
  [NORMAL] = { -- Identifier, Operator, Delimiter, @variable, @punctuation
    "variable", "variable.member", "variable.parameter", "field", "parameter",
    "property", "property.definition", "operator", "delimiter", "punctuation",
    "punctuation.bracket", "punctuation.delimiter", "none", "embedded", "spell",
  },
}

-- Markdown bits, using Neovim's default Title and Underlined.
M.styles = {
  ["text.title"] = { fg = "#e0e2ea", bold = true },
  ["text.reference"] = { fg = NORMAL, underline = true },
  ["text.uri"] = { fg = NORMAL, underline = true },
}

function M.apply()
  local table_fg = {}
  for color, groups in pairs(M.colors) do
    for _, group in ipairs(groups) do
      table_fg[group] = color
      rift.highlight.set(group, { fg = color })
    end
  end
  -- rift.highlight.set replaces a group's whole style, so a style without a
  -- color (`{ italic = true }`) keeps the table's color.
  for group, style in pairs(M.styles) do
    local merged = { fg = table_fg[group] }
    for k, v in pairs(style) do merged[k] = v end
    rift.highlight.set(group, merged)
  end
end

-- Everything below is for exact mode.

local is_windows = package.config:sub(1, 1) == "\\"
local sep = is_windows and "\\" or "/"

local function file_exists(path)
  return rift.fs.exists(path)
end

local function read_file(path)
  return (rift.fs.read(path))
end

local function write_file(path, text)
  return rift.fs.write(path, text)
end

-- Find an executable on PATH (on Windows it could be .exe, .cmd or .bat).
local function which(name)
  for dir in (rift.env.get("PATH") or ""):gmatch(is_windows and "[^;]+" or "[^:]+") do
    for _, ext in ipairs(is_windows and { ".exe", ".cmd", ".bat", "" } or { "" }) do
      if file_exists(dir .. sep .. name .. ext) then return dir .. sep .. name .. ext end
    end
  end
end

-- Run a program in the background and call cb(ok) when it exits.
local function run(cmd, args, cb)
  local job = rift.job.start({
    cmd = cmd,
    args = args,
    on_exit = function(code) if cb then cb(code == 0) end end,
  })
  job:close_stdin()
end

local opts -- set in setup

local KIND = "drewgo."
-- Change the name if the dump format changes, so old dumps get ignored.
local COLORS = "colors-v2.lua"

-- Runs inside Neovim with my full config and dumps every highlight group
-- as { fg, bg, a }. `a` is a bitmask: 1 bold, 2 italic, 4 underline,
-- 8 strikethrough, 16 reverse, 32 nocombine.
local DUMP_SCRIPT = [==[
local BITS = {
  bold = 1, italic = 2, underline = 4, undercurl = 4, underdouble = 4,
  underdotted = 4, underdashed = 4, strikethrough = 8, reverse = 16,
  nocombine = 32,
}
local out = {}
for name in pairs(vim.api.nvim_get_hl(0, {})) do
  local r = vim.api.nvim_get_hl(0, { name = name, link = false })
  local a = 0
  for k, bit in pairs(BITS) do
    if r[k] and a % (bit * 2) < bit then a = a + bit end
  end
  local parts = {}
  if r.fg then parts[#parts + 1] = string.format('fg = "%06x"', r.fg) end
  if r.bg then parts[#parts + 1] = string.format('bg = "%06x"', r.bg) end
  if a ~= 0 then parts[#parts + 1] = "a = " .. a end
  out[#out + 1] = string.format("[%q] = { %s },", name, table.concat(parts, ", "))
end
table.sort(out)
local path = vim.env.RIFT_DREWGO_OUT
local f = assert(io.open(path .. ".tmp", "wb"))
f:write("return {\n", table.concat(out, "\n"), "\n}\n")
f:close()
os.remove(path)
os.rename(path .. ".tmp", path)
]==]

-- Runs inside a clean Neovim:
--   nvim --clean --headless -l highlight.lua <text> <name> <out> <colors> <init>
-- It does what vim.treesitter.highlighter does: stack every capture by
-- priority, take the top color, and add up bold/italic/etc. Then it writes
-- "start end key" lines, where key is the fg color plus "-biusr" and "_bg"
-- when those are set. Whitespace gets folded into the runs around it so
-- there are fewer of them.
local HIGHLIGHT_SCRIPT = [==[
local src, name, out, colors_file, init_file = arg[1], arg[2], arg[3], arg[4], arg[5]
local cfg = vim.fn.stdpath("config")
local data = vim.fn.stdpath("data")

vim.cmd("filetype plugin off | filetype indent off | syntax off")
local dirs = { data .. "/site" }
for _, d in ipairs(vim.fn.glob(data .. "/lazy/*", false, true)) do dirs[#dirs + 1] = d end
dirs[#dirs + 1] = cfg
for _, d in ipairs(dirs) do
  if vim.uv.fs_stat(d) then vim.opt.rtp:prepend(d) end
end
vim.opt.rtp:append(cfg .. "/after")
vim.cmd("augroup filetypedetect | runtime! ftdetect/*.vim ftdetect/*.lua | augroup END")
pcall(require, "nvim-treesitter.query_predicates")
pcall(require, "nvim-treesitter.parsers")
if init_file and init_file ~= "" then dofile(init_file) end

local groups = dofile(colors_file)

local f = assert(io.open(src, "rb"))
local text = f:read("a")
f:close()
local lines = vim.split(text, "\n", { plain = true })

local buf = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_name(buf, name)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
vim.api.nvim_buf_call(buf, function() vim.cmd("filetype detect") end)
local ft = vim.bo[buf].filetype

local o = assert(io.open(out .. ".tmp", "wb"))
local function finish()
  o:close()
  os.remove(out)
  os.rename(out .. ".tmp", out)
end
o:write("ft ", ft, "\n")
local lang = ft ~= "" and (vim.treesitter.language.get_lang(ft) or ft) or nil
local ok, parser = pcall(vim.treesitter.get_parser, buf, lang, { error = false })
if not lang or not ok or not parser then return finish() end
parser:parse(true)

local band, bor = bit.band, bit.bor
local VISIBLE_ON_SPACE = 4 + 8 + 16 -- underline, strikethrough, reverse
local NOCOMBINE = 32

-- @keyword.function.lua falls back to @keyword.function, then @keyword.
local style_cache = {}
local function style_of(group)
  local v = style_cache[group]
  if v == nil then
    v = false
    local g = group
    while g do
      local st = groups[g]
      if st ~= nil then
        v = st
        break
      end
      g = g:match("^(.*)%.[^.]*$")
    end
    style_cache[group] = v
  end
  return v
end

local normal_st = groups.Normal or {}
local normal_fg = normal_st.fg or "ebdbb2"
-- A background equal to Normal's draws nothing.
local function real_bg(bg)
  if bg ~= normal_st.bg then return bg end
end

local line_start, pos = {}, 0
for i, l in ipairs(lines) do
  line_start[i - 1] = pos
  pos = pos + #l + 1
end
local total = pos - 1

local caps, seq = {}, 0
parser:for_each_tree(function(tstree, tree)
  local tlang = tree:lang()
  local q = vim.treesitter.query.get(tlang, "highlights")
  if not q then return end
  for id, node, metadata in q:iter_captures(tstree:root(), buf, 0, -1) do
    local cname = q.captures[id]
    if cname:sub(1, 1) ~= "_" then
      seq = seq + 1
      local st = style_of("@" .. cname .. "." .. tlang)
      if st and (st.fg or st.bg or st.a) then
        local pri = tonumber(metadata.priority or (metadata[id] and metadata[id].priority)) or 100
        if cname == "nospell" then pri = pri + 1 end
        local r = vim.treesitter.get_range(node, buf, metadata[id])
        local s = (line_start[r[1]] or total) + r[2]
        local e = math.min((line_start[r[4]] or total) + r[5], total)
        if e > s then caps[#caps + 1] = { pri, seq, s, e, st } end
      end
    end
  end
end)

-- Stack them bottom to top.
table.sort(caps, function(x, y)
  if x[1] ~= y[1] then return x[1] < y[1] end
  return x[2] < y[2]
end)
local fg, bg, at = {}, {}, {}
for _, c in ipairs(caps) do
  local st = c[5]
  local sfg, sbg, sa = st.fg, real_bg(st.bg), st.a or 0
  local reset = band(sa, NOCOMBINE) ~= 0
  sa = band(sa, NOCOMBINE - 1)
  for b = c[3], c[4] - 1 do
    if sfg then fg[b] = sfg end
    if sbg then bg[b] = sbg end
    if reset then at[b] = sa elseif sa ~= 0 then at[b] = bor(at[b] or 0, sa) end
  end
end

local LETTERS = { { 1, "b" }, { 2, "i" }, { 4, "u" }, { 8, "s" }, { 16, "r" } }
local function key(f, a, k)
  local s = f
  if a ~= 0 then
    s = s .. "-"
    for _, l in ipairs(LETTERS) do
      if band(a, l[1]) ~= 0 then s = s .. l[2] end
    end
  end
  if k then s = s .. "_" .. k end
  return s
end

-- run_vis is how the current run looks on whitespace.
local run_s, run_k, run_vis, last_e
local function flush()
  if run_s then o:write(run_s, " ", last_e, " ", run_k, "\n") end
  run_s = nil
end
for b = 0, total - 1 do
  local ch = text:byte(b + 1)
  local a = at[b] or 0
  if ch == 32 or ch == 9 or ch == 10 or ch == 13 then
    local vis = key("", band(a, VISIBLE_ON_SPACE), bg[b])
    if run_s and vis == run_vis then
      if vis ~= "" then last_e = b + 1 end
    elseif vis == "" then
      flush()
    else
      flush()
      run_s, run_k, run_vis, last_e = b, key(fg[b] or normal_fg, a, bg[b]), vis, b + 1
    end
  else
    local k = key(fg[b] or normal_fg, a, bg[b])
    if k ~= run_k or not run_s then
      flush()
      run_s, run_k, run_vis = b, k, key("", band(a, VISIBLE_ON_SPACE), bg[b])
    end
    last_e = b + 1
  end
end
flush()
finish()
]==]

local function path(name) return opts.cache_dir .. sep .. name end

local function ensure_cache_dir(cb)
  pcall(rift.fs.mkdir, opts.cache_dir, { parents = true })
  cb()
end

local function lua_str(p) return "'" .. p:gsub("\\", "/"):gsub("'", "\\'") .. "'" end

local function dump_args()
  return {
    "--headless",
    "--cmd", "lua vim.env.RIFT_DREWGO_OUT = " .. lua_str(path(COLORS)),
    "-c", "lua dofile(" .. lua_str(path("dump.lua")) .. ")",
    "-c", "qa!",
  }
end

-- Dump the colors in the background; cb() when they're written.
local function dump_colors(cb)
  run(M.nvim_path, dump_args(), cb)
end

local function write_scripts(cb)
  ensure_cache_dir(function()
    write_file(path("highlight.lua"), HIGHLIGHT_SCRIPT)
    write_file(path("dump.lua"), DUMP_SCRIPT)
    write_file(path("init.lua"), opts.nvim_init or "")
    if cb then cb() end
  end)
end

local applied = {} -- buffer id -> the text its highlights were made for

local function clear(buf)
  (buf or rift.buf()):unannotate({ ns = KIND })
end

-- One annotation kind per look ("drewgo.ff922f-b"), registered the first
-- time it shows up. No description, or rift shows it as a hover tooltip.
local ATTRS = { b = "bold", i = "italic", u = "underline", s = "strike", r = "reverse" }
local registered = {}
local function kind_for(key)
  local kind = KIND .. key
  if not registered[key] then
    registered[key] = true
    local fg, rest = key:match("^(%x%x%x%x%x%x)(.*)$")
    local style = { fg = "#" .. fg }
    for l in (rest:match("^%-(%a+)") or ""):gmatch(".") do style[ATTRS[l]] = true end
    local bg = rest:match("_(%x%x%x%x%x%x)$")
    if bg then style.bg = "#" .. bg end
    rift.annotation.register_kind(kind, { style = style })
  end
  return kind
end

-- The current buffer's name and text, or nothing if it isn't a real file.
local function current()
  if not M.nvim_path then return end
  local buf = rift.buf()
  local info = buf:info()
  if info.kind ~= "file" and info.kind ~= "scratch" then return end
  local name = info.path or info.name
  if not name or name == "" then return end
  return name, table.concat(buf:lines(), "\n"), buf
end

local generation = 0 -- bumped per run, so only the newest result is used
local finished       -- { buf, text } of a run whose out.txt is ready

-- Highlight the current buffer. Skips it if the text hasn't changed, unless
-- `force` is set. Neovim runs in the background; when it's done, the result
-- is applied from rift.schedule.
local apply
function M.highlight(force)
  local name, text, handle = current()
  if not name then return end
  local buf = handle.id
  if not force and applied[buf] == text then return end
  applied[buf] = text
  generation = generation + 1
  local gen = generation
  if #text > opts.max_bytes then
    clear(handle)
    return
  end

  local function highlight()
    if gen ~= generation then return end
    if not file_exists(path("highlight.lua")) then
      applied[buf] = nil -- still writing the scripts; setup runs this again
      return
    end
    write_file(path("buffer.txt"), text)
    write_file(path("out.txt"), "")
    run(M.nvim_path, { "--clean", "--headless", "-l", path("highlight.lua"), path("buffer.txt"),
      name, path("out.txt"), path(COLORS), path("init.lua") }, function()
      if gen ~= generation then return end
      finished = { buf = buf, text = text }
      rift.schedule(apply)
    end)
  end
  if file_exists(path(COLORS)) then highlight() else dump_colors(highlight) end
end

-- Add the highlights from the last finished run, if that buffer is still
-- showing the same text.
function apply()
  local done = finished
  finished = nil
  local _, text, buf = current()
  if not done or not buf or buf.id ~= done.buf or text ~= done.text then return end
  local out = read_file(path("out.txt"))
  if not out or out == "" then return end

  -- 0-based byte offsets in the text -> positions.
  local starts, off = {}, 0
  for i, l in ipairs(buf:lines()) do
    starts[i] = off
    off = off + #l + 1
  end
  local function pos(o)
    local lo, hi = 1, #starts
    while lo < hi do
      local mid = (lo + hi + 1) // 2
      if starts[mid] <= o then lo = mid else hi = mid - 1 end
    end
    return { row = lo, col = o - starts[lo] }
  end

  clear(buf)
  local n = 0
  for s, e, k in out:gmatch("(%d+) (%d+) ([%w_%-]+)\n") do
    buf:annotate({ ns = KIND, kind = kind_for(k),
      range = { start = pos(tonumber(s)), stop = pos(tonumber(e)) } })
    n = n + 1
  end
  M.last_count = n
  M.last_filetype = out:match("^ft (%S*)")
end

local function setup_exact()
  M.nvim_path = which(opts.nvim) or (file_exists(opts.nvim) and opts.nvim) or nil
  if not M.nvim_path then
    rift.notify("rift-drewgo-theme: " .. opts.nvim .. " not found on PATH", "warn")
    return
  end

  -- `:NvimSyntax` always re-runs. `:NvimSyntax changed` skips a buffer that
  -- hasn't changed.
  rift.cmd.register("NvimSyntax", function(ctx)
    M.highlight(ctx.args[1] ~= "changed")
  end, { desc = "Re-highlight this buffer the way Neovim does" })
  rift.cmd.register("NvimSyntaxColors", function()
    dump_colors(function()
      applied = {}
      M.highlight(true)
    end)
  end, { desc = "Reload colors from the Neovim config, then re-highlight" })

  -- Refresh the colors in the background; the next run picks them up.
  write_scripts(function()
    if file_exists(path(COLORS)) then dump_colors() end
    M.highlight(false) -- in case a buffer opened before the scripts were there
  end)
  -- Event handlers just schedule the real work, so they return quickly.
  local function queue(force)
    local name, text, buf = current()
    if not name or (not force and applied[buf.id] == text) then return end
    rift.schedule(function() M.highlight(force) end)
  end
  rift.event.on("BufOpen", function() queue(true) end)
  rift.event.on("BufEnter", function() queue(false) end)
  rift.event.on("BufReload", function() queue(true) end)
  -- CursorHold only fires once per cursor spot, so an edit that doesn't move
  -- the cursor (x, r) would never refresh. TextChanged catches that.
  -- Normal typing moves the cursor, so this doesn't run on every key.
  local held -- where the last CursorHold happened
  local function here()
    local c = rift.win():cursor()
    return { rift.buf().id, c.row, c.col }
  end
  rift.event.on("CursorHold", function()
    held = here()
    queue(false)
  end)
  rift.event.on("CursorMoved", function()
    local h = here()
    if held and (h[1] ~= held[1] or h[2] ~= held[2] or h[3] ~= held[3]) then held = nil end
  end)
  rift.event.on("TextChanged", function()
    if not held then return end
    local h = here()
    if h[1] == held[1] and h[2] == held[2] and h[3] == held[3] then queue(false) end
  end)
end

-- `styles` overrides single groups, e.g. { comment = { italic = true } }.
-- `exact` turns on Neovim mode. The rest of `opts` above is for that.
function M.setup(o)
  opts = o
  if opts.cache_dir == "" then
    opts.cache_dir = (rift.env.get("TEMP") or rift.env.get("TMPDIR") or "/tmp") .. sep .. "rift-drewgo-theme"
  end
  for group, style in pairs(opts.styles) do M.styles[group] = style end
  M.apply()
  rift.cmd.register("DrewgoColors", M.apply, { desc = "Set the syntax colors to my Neovim's again" })
  if opts.exact then setup_exact() end
end

return M
