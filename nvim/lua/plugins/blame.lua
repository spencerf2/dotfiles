-- Recolor blame.nvim's per-commit highlight groups as a full-range age gradient.
--
-- blame.nvim names one highlight group per commit (by 7-char hash). Given a
-- `colors` palette it spreads commits across that palette by age *rank*, but its
-- spread *centers* the used range whenever a file has fewer commits than palette
-- stops — so the darkest/brightest shades never show and separation collapses
-- (e.g. 4 commits land mid-ramp instead of at the ends). We sidestep that: sort
-- the commits actually present oldest -> newest and map them across the FULL
-- gradient below, so its endpoints are always used and adjacent commits are
-- maximally separated regardless of how many there are. Rank-based, not date-
-- proportional: maximizes separation at the cost of reading absolute age.
--
-- Turbo-style multi-hue ramp (heatmap semantics: old = cold blue, new = hot red).
-- A single-hue-family ramp tops out at ~10-12 distinguishable steps because it can
-- only vary lightness; crossing ~7 hue families gives adjacent-rank commits a hue
-- change, not just a lightness change. Endpoints are pulled in from true turbo's
-- near-black extremes so every stop stays legible on a dark background.
local GRADIENT = {
  { 0x4E, 0x46, 0xE4 }, -- oldest: indigo  #4E46E4
  { 0x2E, 0x83, 0xF6 }, -- azure           #2E83F6
  { 0x1B, 0xC7, 0xC2 }, -- cyan            #1BC7C2
  { 0x3F, 0xE0, 0x56 }, -- green           #3FE056
  { 0xB2, 0xE3, 0x2C }, -- lime            #B2E32C
  { 0xFA, 0xC8, 0x22 }, -- gold            #FAC822
  { 0xF8, 0x83, 0x1C }, -- orange          #F8831C
  { 0xEF, 0x3E, 0x2B }, -- red             #EF3E2B
  { 0xDC, 0x24, 0x50 }, -- newest: crimson #DC2450
}

-- Piecewise-linear interpolation across GRADIENT waypoints; t in [0,1].
local function gradient_color(t)
  local pos = t * (#GRADIENT - 1)
  local lo = math.floor(pos)
  local frac = pos - lo
  local a = GRADIENT[lo + 1]
  local b = GRADIENT[lo + 2] or a
  return string.format(
    "#%02X%02X%02X",
    math.floor(a[1] + (b[1] - a[1]) * frac + 0.5),
    math.floor(a[2] + (b[2] - a[2]) * frac + 0.5),
    math.floor(a[3] + (b[3] - a[3]) * frac + 0.5)
  )
end

---@param blamed_lines table[] blame.nvim porcelain lines ({hash, author_time, ...})
local function apply_age_gradient(blamed_lines)
  if not blamed_lines then
    return
  end
  -- Unique commits with their author time; skip uncommitted (all-zero) hashes.
  local time_of = {}
  for _, line in ipairs(blamed_lines) do
    local h = line.hash
    if h and not h:match("^0+$") and not time_of[h] then
      time_of[h] = line.author_time or 0
    end
  end
  local hashes = {}
  for h in pairs(time_of) do
    hashes[#hashes + 1] = h
  end
  table.sort(hashes, function(a, b)
    return time_of[a] < time_of[b]
  end)
  local n = #hashes
  for i, h in ipairs(hashes) do
    local t = n > 1 and (i - 1) / (n - 1) or 1 -- 0 = oldest, 1 = newest
    vim.api.nvim_set_hl(0, h:sub(1, 7), { fg = gradient_color(t) })
  end
end

return {
  "FabijanZulj/blame.nvim",
  cmd = { "BlameToggle" },
  keys = {
    { "<leader>gb", "<cmd>BlameToggle<cr>", desc = "Git blame (toggle)" },
  },
  opts = {
    date_format = "%Y-%m-%d",
    virtual_style = "right_align",
    merge_consecutive = false,
    -- Per-commit colors are set by apply_age_gradient (full-range age gradient),
    -- so the built-in `colors` palette is intentionally omitted here.
  },
  config = function(_, opts)
    require("blame").setup(opts)
    -- Row-align the blame window with diff-mode code windows (diffview).
    require("sf.blame_diff_mirror").setup()
    -- Every render path — initial open AND blame-stack push/pop (which reuses the
    -- window and never re-fires FileType) — funnels through window_view:open, and
    -- that always calls highlights.create_highlights_per_hash before drawing. Wrap
    -- that one choke point so the gradient is recomputed for whichever commit set
    -- the view currently blames (stack pushes re-blame at older revisions).
    local highlights = require("blame.highlights")
    local orig_create = highlights.create_highlights_per_hash
    highlights.create_highlights_per_hash = function(parsed_lines, config)
      orig_create(parsed_lines, config) -- keeps ctermfg + uncommitted-hash fallback
      apply_age_gradient(parsed_lines)
    end
  end,
  init = function()
    vim.api.nvim_create_autocmd("FileType", {
      pattern = "blame",
      callback = function(args)
        vim.keymap.set("n", "D", function()
          local view = require("blame").last_opened_view
          if not view or not view.blamed_lines then
            return
          end
          local row = vim.api.nvim_win_get_cursor(0)[1]
          local commit = view.blamed_lines[row]
          if not commit or not commit.hash or commit.hash:match("^0+$") then
            vim.notify("No commit on this line (uncommitted change?)", vim.log.levels.WARN)
            return
          end
          -- Diffview's `--` filter needs the file's path *at the blamed commit*, not the
          -- buffer's current path: the two diverge after a move/rename, and diffing a
          -- historical commit against the current path silently yields "Changes (0)".
          -- git's porcelain `filename` is that historical path, relative to the repo root.
          local to_path = commit.filename
          if not to_path then
            vim.notify("No filename in blame data for this line", vim.log.levels.WARN)
            return
          end
          -- Git's 'previous' field gives the prior commit + path for this line,
          -- even across merges and renames. Falls back to <hash>~1 / same path
          -- when unset (e.g. the commit that first added the file).
          local from_rev, from_path
          if commit.previous then
            from_rev, from_path = commit.previous:match("^(%S+)%s+(.+)$")
          end
          from_rev = from_rev or (commit.hash .. "~1")
          from_path = from_path or to_path
          -- Pass both old + new paths so diffview catches rename diffs cleanly.
          local paths
          if from_path == to_path then
            paths = vim.fn.fnameescape(to_path)
          else
            paths = vim.fn.fnameescape(from_path) .. " " .. vim.fn.fnameescape(to_path)
          end
          vim.cmd(("DiffviewOpen %s..%s -- %s"):format(from_rev, commit.hash, paths))
        end, { buffer = args.buf, desc = "Diffview: this commit's diff for this file" })
      end,
    })
  end,
}
