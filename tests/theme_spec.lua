-- Tests for rift-drewgo-theme. Run from the repo root:
--   python rift-test/run.py rift-drewgo-theme
-- The exact-mode tests start a real headless Neovim with your config, so they
-- need nvim on PATH and take a few seconds each.
local t = require("rift-test")

-- The foreground rift has for a highlight group, lowercased ("#ff922f").
local function fg(group)
  local hl = rift.highlight.get(group)
  return hl and hl.fg and tostring(hl.fg):lower()
end

describe("the colors table", function()
  local expected = {
    keyword = "#ff922f", ["keyword.return"] = "#ff922f", conditional = "#ff922f",
    ["function"] = "#8ec07c", ["method.call"] = "#8ec07c",
    type = "#fabd2f", string = "#b8bb26", number = "#d3869b", boolean = "#d3869b",
    ["variable.builtin"] = "#83a598", tag = "#83a598",
    comment = "#928374", variable = "#ebdbb2", operator = "#ebdbb2",
  }
  for group, color in pairs(expected) do
    it("colors " .. group .. " " .. color, function()
      t.eq(color, fg(group))
    end)
  end

  it("makes Markdown titles bold", function()
    t.eq(true, rift.highlight.get("text.title").bold)
  end)

  it(":DrewgoColors puts the colors back after a reset", function()
    rift.highlight.reset()
    t.feed(":DrewgoColors<CR>")
    t.eq("#ff922f", fg("keyword"))
  end)
end)

describe("styles", function()
  describe("with a color", function()
    t.config({ styles = { comment = { fg = "#123456", italic = true } } })

    it("override the group", function()
      t.eq("#123456", fg("comment"))
      t.eq(true, rift.highlight.get("comment").italic)
    end)
  end)

  describe("without a color (the README's own example)", function()
    t.config({ styles = { comment = { italic = true } } })

    it("keep the table's color", function()
      t.eq(true, rift.highlight.get("comment").italic)
      t.eq("#928374", fg("comment"))
    end)
  end)
end)

describe("exact mode", function()
  t.config({ exact = true })

  -- Annotations drawn by exact mode. Filtered by kind because an `ns`
  -- filter only matches annotations owned by the calling plugin, and this
  -- test runs as the rift-test harness.
  local function drawn()
    local out = {}
    for _, a in ipairs(t.buf():annotations({})) do
      if a.kind:match("^drewgo%.") then out[#out + 1] = a end
    end
    return out
  end

  -- Annotation kinds drawn by exact mode at row, col.
  local function kinds_at(row, col)
    local out = {}
    for _, a in ipairs(drawn()) do
      local r = a.range
      if r and r.start.row == row and r.start.col <= col
        and (r.stop.row > row or r.stop.col > col) then
        out[#out + 1] = a.kind
      end
    end
    return out
  end

  it("colors a keyword the way Neovim does", function()
    t.buffer({ "local x = 1" }, { name = "a.lua" })
    t.wait_until(function() return #kinds_at(1, 0) > 0 end, 30000)
    local kinds = kinds_at(1, 0)
    t.eq(1, #kinds, "annotations on `local`")
    t.ok(tostring(kinds[1]):match("^drewgo%.ff922f"), "`local` drawn as " .. tostring(kinds[1]))
  end)

  it("refreshes after typing on another line", function()
    t.buffer({ "local x = 1", "" }, { name = "a.lua" })
    -- Fixed waits, not t.wait_until: its checks are keypresses, and they
    -- upset the CursorHold this refresh relies on.
    t.wait(8000)
    t.feed("jilocal y = 2<Esc>")
    t.wait(3000)
    local kinds = kinds_at(2, 0)
    t.ok(#kinds == 1 and tostring(kinds[1]):match("^drewgo%.ff922f"), "`local` on line 2 not recolored")
  end)

  describe("with max_bytes = 5", function()
    t.config({ exact = true, max_bytes = 5 })

    it("leaves bigger files to the colors table", function()
      t.buffer({ "local x = 1" }, { name = "a.lua" })
      t.wait(5000)
      t.eq(0, #drawn())
    end)
  end)

  describe("without Neovim", function()
    t.config({ exact = true, nvim = "no-such-nvim" })

    it("warns once and keeps the colors table", function()
      t.buffer({ "local x = 1" }, { name = "a.lua" })
      local warned = 0
      for _, m in ipairs(t.messages("warn")) do
        if m.message:find("no%-such%-nvim") then warned = warned + 1 end
      end
      t.eq(1, warned, "warnings")
      t.eq("#ff922f", fg("keyword"))
    end)
  end)
end)
