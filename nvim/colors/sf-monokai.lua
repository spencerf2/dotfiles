require("mini.base16").setup({
  palette = {
    base00 = "#000000", -- default bg (true black)
    base01 = "#403e41", -- lighter bg (line nr, gutter)
    base02 = "#5b595c", -- selection bg
    base03 = "#727072", -- comments, invisibles
    base04 = "#c1c0c0", -- dim fg (status bar)
    base05 = "#fcfcfa", -- default fg
    base06 = "#fdfdf6",
    base07 = "#ffffff",
    base08 = "#ff6188", -- red (errors, deletions)
    base09 = "#fc9867", -- orange (numbers, constants)
    base0A = "#ffd866", -- yellow (classes, function names)
    base0B = "#a9dc76", -- green (strings, additions)
    base0C = "#78dce8", -- cyan (escapes, regex)
    base0D = "#78dce8", -- blue slot (Monokai Pro has no blue — use cyan)
    base0E = "#ab9df2", -- purple (keywords)
    base0F = "#727072", -- dim/deprecated
  },
  use_cterm = true,
})
vim.g.colors_name = "sf-monokai"

-- Matched-character highlighting in popup menus (snacks pickers, noice cmdline, native pmenu)
local match_hl = { fg = "#000000", bg = "#a9dc76", bold = true }
vim.api.nvim_set_hl(0, "SnacksPickerMatch", match_hl)
vim.api.nvim_set_hl(0, "NoicePopupmenuMatch", match_hl)
vim.api.nvim_set_hl(0, "PmenuMatch", match_hl)
vim.api.nvim_set_hl(0, "BlinkCmpLabelMatch", match_hl)
vim.api.nvim_set_hl(0, "CmpItemAbbrMatch", match_hl)

-- Diff backgrounds (mini.base16 gives all four the same grey — make them distinct)
vim.api.nvim_set_hl(0, "DiffAdd", { bg = "#17422a" }) -- whole added line
vim.api.nvim_set_hl(0, "DiffDelete", { bg = "#4a1626" }) -- whole deleted line + filler
vim.api.nvim_set_hl(0, "DiffChange", { bg = "#262335" }) -- line containing a change (fallback outside diffview)
vim.api.nvim_set_hl(0, "DiffText", { bg = "#4d4470", bold = true }) -- changed text (fallback outside diffview)
vim.api.nvim_set_hl(0, "DiffTextAdd", { bg = "#2a6b40", bold = true }) -- added text within a changed line

-- Per-side inline-diff overrides for diffview (wired up via diff_buf_win_enter hook in diffview.lua)
vim.api.nvim_set_hl(0, "SfDiffTextDelete", { bg = "#7d2030", bold = true }) -- LEFT side: deleted text within a changed line
vim.api.nvim_set_hl(0, "SfDiffTextAdd", { bg = "#0d6b39", bold = true }) -- RIGHT side: added text within a changed line
vim.api.nvim_set_hl(0, "SfDiffChangeDelete", { bg = "#1e0b10" }) -- LEFT side: row containing a change (dim red tint)
vim.api.nvim_set_hl(0, "SfDiffChangeAdd", { bg = "#0b1e12" }) -- RIGHT side: row containing a change (dim green tint)

-- Merge-tool (3/4-way) per-window overrides: OURS = cyan, THEIRS = orange.
-- Not red/green — neither parent is an "add" or "delete" relative to the other.
vim.api.nvim_set_hl(0, "SfDiffTextOurs", { bg = "#155a66", bold = true }) -- OURS window: changed text
vim.api.nvim_set_hl(0, "SfDiffTextTheirs", { bg = "#6e4418", bold = true }) -- THEIRS window: changed text
vim.api.nvim_set_hl(0, "SfDiffChangeOurs", { bg = "#0a1a1e" }) -- OURS window: row containing a change
vim.api.nvim_set_hl(0, "SfDiffChangeTheirs", { bg = "#1e1408" }) -- THEIRS window: row containing a change

-- Diffview's deleted-line filler (the ╱ hatch) links to this group, which by
-- default links to Comment — and Comment is brightened above, so the hatch
-- screams. Pin it dark so filler reads as background texture, not content.
vim.api.nvim_set_hl(0, "DiffviewDiffDeleteDim", { fg = "#3a3a3a" })

-- Brighter comments (mini.base16's default base03 #727072 was too dim)
vim.api.nvim_set_hl(0, "Comment", { fg = "#9a989a" })

-- Inline code in markdown (`backtick` words) — mini.base16 leaves these the normal fg
local inline_code_hl = { fg = "#fc9867", bg = "NONE" }
vim.api.nvim_set_hl(0, "RenderMarkdownCodeInline", inline_code_hl)
vim.api.nvim_set_hl(0, "@markup.raw", inline_code_hl)
vim.api.nvim_set_hl(0, "@markup.raw.markdown_inline", inline_code_hl)

-- CSV columns. Neovim's bundled syntax/csv.vim cycles csvCol0..csvCol8 and links
-- them to generic groups, which under mini.base16 puts yellow on two adjacent
-- columns (Type, PreProc). Give the cycle an explicit rainbow instead: six
-- colors over nine slots never puts the same color on neighboring columns,
-- including where column 10 wraps back to csvCol0.
local csv_colors = { "#ff6188", "#fc9867", "#ffd866", "#a9dc76", "#78dce8", "#ab9df2" } -- red orange yellow green cyan purple
for i = 0, 8 do
  vim.api.nvim_set_hl(0, "csvCol" .. i, { fg = csv_colors[i % #csv_colors + 1] })
end

-- Rainbow brackets (rainbow-delimiters.nvim). mini.base16 draws every bracket in
-- dim base0F, which made them hard to read. The plugin colors each pair by
-- nesting depth with these groups, in the order set in plugins/rainbow-delimiters.lua.
vim.api.nvim_set_hl(0, "RainbowDelimiterRed", { fg = "#ff6188" })
vim.api.nvim_set_hl(0, "RainbowDelimiterOrange", { fg = "#fc9867" })
vim.api.nvim_set_hl(0, "RainbowDelimiterYellow", { fg = "#ffd866" })
vim.api.nvim_set_hl(0, "RainbowDelimiterGreen", { fg = "#a9dc76" })
vim.api.nvim_set_hl(0, "RainbowDelimiterCyan", { fg = "#78dce8" })
vim.api.nvim_set_hl(0, "RainbowDelimiterViolet", { fg = "#ab9df2" })

-- Matching bracket pair: a solid purple block stands apart from both the rainbow
-- brackets and the green terminal cursor. mini.base16's grey box did neither.
vim.api.nvim_set_hl(0, "MatchParen", { fg = "#000000", bg = "#ab9df2", bold = true })

-- Delimiters: commas, colons, semicolons, and the dot in a.b. mini.base16's
-- base0F was too dim to read. Keep them gray so they read as structure rather
-- than content, but brighter than comments (#9a989a) and short of the white fg.
vim.api.nvim_set_hl(0, "@punctuation.delimiter", { fg = "#b0aeb0" })
vim.api.nvim_set_hl(0, "Delimiter", { fg = "#b0aeb0" }) -- same glyphs in buffers without a treesitter parser
