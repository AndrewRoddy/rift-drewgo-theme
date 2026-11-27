-- rift-drewgo-theme
--
-- My Neovim colors in rift. By default it just recolors rift's own
-- highlighting. Turn on `exact` and it has a headless Neovim do the
-- highlighting instead, so it matches Neovim exactly. See the README.
local M = {}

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
  for color, groups in pairs(M.colors) do
    for _, group in ipairs(groups) do
      rift.highlight.set(group, { fg = color })
    end
  end
  for group, style in pairs(M.styles) do
    rift.highlight.set(group, style)
  end
end

-- Everything below is for exact mode.

local is_windows = package.config:sub(1, 1) == "\\"
local sep = is_windows and "\\" or "/"

local function file_exists(path)
  local f = io.open(path, "rb")
  if f then f:close() end
  return f ~= nil
end

local function read_file(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("a")
  f:close()
  return s
end

local function write_file(path, text)
  local f, err = io.open(path, "wb")
  if not f then return nil, err end
  f:write(text)
  f:close()
  return true
end

-- Find an executable on PATH (on Windows it could be .exe, .cmd or .bat).
local function which(name)
  for dir in (os.getenv("PATH") or ""):gmatch(is_windows and "[^;]+" or "[^:]+") do
    for _, ext in ipairs(is_windows and { ".exe", ".cmd", ".bat", "" } or { "" }) do
      if file_exists(dir .. sep .. name .. ext) then return dir .. sep .. name .. ext end
    end
  end
end

-- Run a program in the background and call cb(ok) when it exits. rift has
-- no os.execute or io.popen, so nothing here can wait for a process.
local function run(cmd, args, cb)
  local id = rift.job.start({
    cmd = cmd,
    args = args,
    on_exit = function(code) if cb then cb(code == 0) end end,
  })
  rift.job.close_stdin(id)
end

local opts = {
  exact = false, -- have Neovim do the highlighting
  nvim = "nvim",
  max_bytes = 300000, -- bigger files just get the plain colors
  -- Extra Lua for the headless Neovim, for tree-sitter things my config does
  -- outside of queries (custom predicates, language.register, ...).
  nvim_init = "",
  -- Scratch files: the scripts below, the color dump, a copy of the buffer.
  cache_dir = (os.getenv("TEMP") or os.getenv("TMPDIR") or "/tmp") .. sep .. "rift-drewgo-theme",
}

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
  if file_exists(path("highlight.lua")) then return cb() end
  if is_windows then
    run("cmd", { "/C", "mkdir", opts.cache_dir }, cb)
  else
    run("mkdir", { "-p", opts.cache_dir }, cb)
  end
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

local function clear()
  rift.annotations.clear(KIND)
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
    rift.annotations.register_kind(kind, { style = style })
  end
  return kind
end

-- The current buffer's name and text, or nothing if it isn't a real file.
local function current()
  if not M.nvim_path then return end
  local kind = rift.buf_kind()
  if kind ~= "file" and kind ~= "scratch" then return end
  local name = rift.get_filepath()
  if not name or name == "" then return end
  return name, table.concat(rift.get_lines(1, -1), "\n")
end

local generation = 0 -- bumped per run, so only the newest result is used
local finished       -- { buf, text } of a run whose out.txt is ready

-- Highlight the current buffer. Skips it if the text hasn't changed, unless
-- `force` is set. Neovim runs in the background; when it's done, a :lua
-- command applies the result (job callbacks only get 150 ms, and adding
-- every highlight to a big file can take longer).
function M.highlight(force)
  local name, text = current()
  if not name then return end
  local buf = rift.current_buf()
  if not force and applied[buf] == text then return end
  applied[buf] = text
  generation = generation + 1
  local gen = generation
  if #text > opts.max_bytes then
    clear()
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
      rift.exec_action('editor:run:lua _rift_commands["NvimSyntax"].fn({"apply"})')
    end)
  end
  if file_exists(path(COLORS)) then highlight() else dump_colors(highlight) end
end

-- Add the highlights from the last finished run, if that buffer is still
-- showing the same text.
local function apply()
  local done = finished
  finished = nil
  if not done or rift.current_buf() ~= done.buf or select(2, current()) ~= done.text then return end
  local out = read_file(path("out.txt"))
  if not out or out == "" then return end

  clear()
  local n = 0
  for s, e, k in out:gmatch("(%d+) (%d+) ([%w_%-]+)\n") do
    rift.annotations.add { kind = kind_for(k), range = { tonumber(s), tonumber(e) }, owner = "plugin" }
    n = n + 1
  end
  M.last_count = n
  M.last_filetype = out:match("^ft (%S*)")
end

local function setup_exact()
  M.nvim_path = which(opts.nvim) or (file_exists(opts.nvim) and opts.nvim) or nil
  if not M.nvim_path then
    rift.notify("warn", "rift-drewgo-theme: " .. opts.nvim .. " not found on PATH")
    return
  end

  -- `:NvimSyntax` always re-runs. The events below pass "changed" so they
  -- skip buffers that haven't changed. "apply" is M.highlight's own.
  rift.register_command("NvimSyntax", function(args)
    local arg = args and args[1]
    if arg == "apply" then return apply() end
    M.highlight(arg ~= "changed")
  end, "Re-highlight this buffer the way Neovim does")
  rift.register_command("NvimSyntaxColors", function()
    dump_colors(function()
      applied = {}
      M.highlight(true)
    end)
  end, "Reload colors from the Neovim config, then re-highlight")

  -- Only hook the events once, even if setup runs again.
  if M._registered then
    write_scripts()
    return
  end
  M._registered = true
  -- Refresh the colors in the background; the next run picks them up.
  write_scripts(function()
    if file_exists(path(COLORS)) then dump_colors() end
    M.highlight(false) -- in case a buffer opened before the scripts were there
  end)
  -- rift kills event handlers that take over 150 ms, but not commands, so
  -- the handlers just queue a :lua that does the real work.
  local function queue(force)
    local name, text = current()
    if not name or (not force and applied[rift.current_buf()] == text) then return end
    rift.exec_action('editor:run:lua _rift_commands["NvimSyntax"].fn({'
      .. (force and '"force"' or '"changed"') .. '})')
  end
  rift.on("BufOpen", function() queue(true) end)
  rift.on("BufEnter", function() queue(false) end)
  rift.on("BufReload", function() queue(true) end)
  -- CursorHold only fires once per cursor spot, so an edit that doesn't move
  -- the cursor (x, r) would never refresh. TextChangedCoarse catches that.
  -- Normal typing moves the cursor, so this doesn't run on every key.
  local held -- where the last CursorHold happened
  rift.on("CursorHold", function(ev)
    held = { ev.buf, ev.row, ev.col }
    queue(false)
  end)
  rift.on("CursorMoved", function(ev)
    if held and (ev.buf ~= held[1] or ev.row ~= held[2] or ev.col ~= held[3]) then held = nil end
  end)
  local function edited_in_place()
    if not held or rift.current_buf() ~= held[1] then return end
    local row, col = rift.get_cursor()
    if row == held[2] and col == held[3] then queue(false) end
  end
  rift.on("TextChangedCoarse", edited_in_place)
  -- dd, d{motion} and c{motion} don't fire TextChangedCoarse, so those wait
  -- until the cursor moves.
end

-- `styles` overrides single groups, e.g. { comment = { italic = true } }.
-- `exact` turns on Neovim mode. The rest of `opts` above is for that.
function M.setup(user_opts)
  user_opts = user_opts or {}
  for group, style in pairs(user_opts.styles or {}) do M.styles[group] = style end
  for k, v in pairs(user_opts) do
    if k ~= "styles" then opts[k] = v end
  end
  M.apply()
  rift.register_command("DrewgoColors", M.apply, "Set the syntax colors to my Neovim's again")
  if opts.exact then setup_exact() end
end

return M
