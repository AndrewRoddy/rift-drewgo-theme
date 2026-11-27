# rift-drewgo-theme

rift's syntax colors set to what my Neovim draws: `#ff922f` keywords,
`#8ec07c` functions, `#fabd2f` types, `#b8bb26` strings, `#d3869b` numbers
and constants, `#83a598` builtins and specials, `#928374` comments, and
`#EBDBB2` for variables, operators and punctuation.

It works two ways:

- **The colors table** (default). rift's own tree-sitter highlighting with my
  colors. Fast, live as you type, no Neovim needed.
- **Exact mode** (`exact = true`). Asks a headless Neovim to highlight the
  buffer, so every byte matches what my Neovim draws: same parsers, same
  queries, same colors, bold, italic, underline and strikethrough. Slower,
  and needs Neovim installed.

The background and normal text (`#282820` / `#EBDBB2`) come from rift's
`gruvbox` theme, which `init.lua` sets (`:set theme gruvbox`). This plugin
only colors the text.

## The colors table

| Color | Neovim groups (my config) | rift captures |
|---|---|---|
| `#ff922f` | Keyword, Statement, PreProc | `keyword.*`, `conditional`, `repeat`, `preproc`, `label`, `attribute`, ... |
| `#8ec07c` | Function | `function.*`, `method`, `method.call` |
| `#fabd2f` | Type | `type`, `type.builtin` |
| `#b8bb26` | String, Character | `string`, `character` |
| `#d3869b` | Number, Boolean, Constant | `number`, `float`, `boolean`, `constant` |
| `#83a598` | Special, `@module`, `@*.builtin` | `module`, `constant.builtin`, `variable.builtin`, `string.escape`, `tag`, ... |
| `#928374` | Comment | `comment` |
| `#EBDBB2` | Identifier, Operator, Delimiter | `variable.*`, `property`, `operator`, `punctuation.*` |

The colors are a table in `init.lua` (laid out like
`code_colors` in my Neovim config), set with `rift.highlight.set`. That also
colors rift-splunk, whose highlighting uses the same groups.

### How the table was made

`tools/resolve.lua` runs inside Neovim with my config and asks what style
Neovim's highlighter gives each capture name that rift's queries use
(`tools/captures.txt`). It applies the same fallback Neovim does
(`@keyword.return` → `@keyword`), so groups my config doesn't set get
Neovim's default links: `@attribute` is `PreProc` (`#ff922f`), `@tag` is
`Special` (`#83a598`), and so on. All 72 captures in rift 0.7.7 come out the
same in rift as in Neovim.

Some of rift's queries use older capture names. Those get the color of the
name Neovim's queries use now, so `if` is a keyword in both:

| rift | Neovim |
|---|---|
| `conditional`, `repeat` | `@keyword.conditional`, `@keyword.repeat` |
| `field`, `parameter` | `@variable.member`, `@variable.parameter` |
| `method`, `method.call` | `@function.method`, `@function.method.call` |
| `storageclass`, `type.qualifier` | `@keyword.modifier` |
| `preproc` | `@keyword.directive` |
| `text.title`, `text.uri`, `text.literal` | `@markup.heading`, `@markup.link.url`, `@markup.raw` |

To redo it after changing my Neovim colors, run this from this folder and
update the tables to match:

```sh
nvim --headless -i NONE -c "luafile tools/resolve.lua" -c "qa!"
```

The table gives the same colors, not the same parsing. rift's grammars and
queries aren't nvim-treesitter's, so a few tokens are captured differently
(one may call something a `variable` where the other says `property`).
Exact mode fixes that.

## Exact mode

It doesn't imitate Neovim, it asks it. A headless `nvim --clean` parses the
buffer with the parsers and queries from my Neovim setup (nvim-treesitter,
injections, `#set! priority`, my own `queries/`), resolves every capture to
the look my config gives it, and hands back byte ranges. rift draws them
over its own highlighting, which still has the colors table, so text edited
since the last run keeps those colors until the next one.

Checked against what Neovim actually draws, through a real UI client, for
C, CSS, Go, HTML (with `<style>`/`<script>`), JavaScript, JSON, Lua,
Markdown (with code blocks), PowerShell, Python, Rust, shell, TOML,
TypeScript, TSX, YAML, and custom parsers (psu, Splunk, Splunk dashboards).
Every byte matches: color, bold, italic, underline, strikethrough and
background.

Needs Neovim 0.10+ on `PATH`, with the tree-sitter parsers installed
(nvim-treesitter or `site/parser`). Plugins installed by lazy.nvim
(`stdpath("data")/lazy/*`) are found automatically, as is the config
directory (`queries/`, `ftdetect/`).

If you turn it on, turn off rift-splunk: exact mode already highlights
Splunk through Neovim.

### How it works

- **Colors.** A headless `nvim` with the full config dumps every highlight
  group (links resolved: fg, bg, bold/italic/underline/strikethrough/reverse)
  to `colors-v2.lua`. This happens once per rift session, in the background
  (the first ever run waits for it). Each refresh then runs `nvim --clean`,
  which takes about 0.1 s instead of starting the whole config.
- **Highlighting.** The same rules as `vim.treesitter.highlighter`: every
  tree including injections, in `for_each_tree` order. On each byte the
  captures stack from lowest priority to highest (the later capture on top
  for a tie) and combine like Neovim's: the top one that sets a color wins,
  and bold/italic/... add up (`nocombine` resets them). `@capture.lang`
  falls back to parent groups (`@keyword.function` → `@keyword`).
- **Drawing.** Each distinct look becomes one annotation kind
  (`drewgo.ff922f-b`), registered once with its style, and each run of text
  is an annotation of that kind (the same way
  [rift-markdown](https://github.com/Monster0506/rift-markdown) styles
  headings).
- **When.** On opening or entering a buffer, on CursorHold when the text
  changed since the last run, and right after an edit that leaves the
  cursor where it was (`x`, `r` at the cursor), since CursorHold doesn't
  fire twice at one position. The run is synchronous, about 0.1–0.2 s for a
  typical file, because a rift plugin only gets a background process's
  result when something else happens (a key or CursorHold).

### Limitations

- LSP semantic tokens aren't included. Neovim colors some tokens from the
  language server on top of tree-sitter (clangd marks operators and types,
  for example), so those can differ.
- Highlights from other Neovim plugins (color swatches, ...) aren't
  included. Undercurl and the other underline styles draw as a plain
  underline, and the underline color isn't kept.
- `dd`, `d{motion}` and `c{motion}` that leave the cursor in place don't
  refresh until the cursor next moves: rift gives plugins no event after
  them.
- rift waits for each run. On very large files that's noticeable, which is
  what `max_bytes` is for.

## Options

```lua
require("rift-drewgo-theme").setup({
  -- Override single groups of the colors table.
  styles = { comment = { fg = "#928374", italic = true } },

  -- Exact mode, and its options:
  exact = true,
  nvim = "nvim",
  max_bytes = 300000,
  -- Anything the Neovim config does to tree-sitter outside of queries:
  nvim_init = [[
    vim.treesitter.language.register("xml", "splunkxml")
  ]],
})
```

| Option | Default | |
|---|---|---|
| `styles` | `{}` | Groups to override after the colors table |
| `exact` | `false` | Highlight through a headless Neovim |
| `nvim` | `"nvim"` | Neovim executable (name on `PATH` or a full path) |
| `max_bytes` | `300000` | Larger buffers keep the colors table only |
| `nvim_init` | `""` | Lua run in the headless Neovim before parsing: custom predicates, `language.register`, ... |
| `cache_dir` | `%TEMP%/rift-drewgo-theme` | Scripts, the color dump and buffer copies |

## Commands

- `:DrewgoColors`: apply the colors table again.
- `:NvimSyntax` (exact mode): re-highlight the current buffer.
- `:NvimSyntaxColors` (exact mode): reload colors from the Neovim config,
  then re-highlight. Do this after changing the colorscheme. (They're also
  refreshed in the background each time rift starts.)

## Install

It's a riftpm package (`plugin.toml` + `init.lua`). Add it to riftpm's list:

```lua
{ "AndrewRoddy/rift-drewgo-theme", opts = { exact = false } }
```

riftpm calls `setup(opts)` for you. Without riftpm, `dofile` the `init.lua`
from your config and call `.setup()` on what it returns.

Tested with rift 0.7.7.
