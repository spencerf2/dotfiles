-- Keep blame.nvim's window view row-aligned with a diff-mode code window.
--
-- A diff window compresses unchanged regions into closed folds and pads
-- changed regions with filler rows; the blame pane is a plain row per file
-- line, so the two drift apart. This module replicates the code window's
-- rendered shape in the blame window: identical manual folds for its closed
-- folds, and virtual blank lines for its filler rows. Both leave the blame
-- buffer's text and line numbers untouched, so blame.nvim's row -> commit
-- mapping (blamed_lines) — which the `D` binding and the blame stack rely
-- on — keeps working.
--
-- Neovim has no fold-open/close event, so the mirror re-syncs on scroll and
-- cursor events, debounced; a fold toggled without any cursor/scroll change
-- can be stale for one movement beat.

local M = {}

local ns = vim.api.nvim_create_namespace("sf_blame_diff_mirror")
local uv = vim.uv or vim.loop
local state ---@type table|nil nil when no mirror is active

---Collect the code window's closed-fold ranges and filler-row counts, plus a
---fingerprint string for cheap no-change detection.
local function capture_shape(code_win)
  return vim.api.nvim_win_call(code_win, function()
    local folds, filler, parts = {}, {}, {}
    local lnum, last = 1, vim.fn.line("$")
    while lnum <= last do
      local fill = vim.fn.diff_filler(lnum)
      if fill > 0 then
        filler[lnum] = fill
        parts[#parts + 1] = lnum .. "+" .. fill
      end
      local fold_end = vim.fn.foldclosedend(lnum)
      if fold_end ~= -1 then
        folds[#folds + 1] = { lnum, fold_end }
        parts[#parts + 1] = lnum .. "-" .. fold_end
        lnum = fold_end + 1
      else
        lnum = lnum + 1
      end
    end
    return { folds = folds, filler = filler, fingerprint = table.concat(parts, ",") }
  end)
end

local function apply_shape(shape)
  local s = state
  vim.api.nvim_win_call(s.blame_win, function()
    vim.cmd("normal! zE")
    for _, range in ipairs(shape.folds) do
      -- A 1-line closed fold renders as one screen row either way, and vim
      -- can't create single-line folds.
      if range[2] > range[1] then
        -- Ranges can briefly exceed the blame buffer during a blame-stack
        -- transition (both buffers re-render, not atomically).
        pcall(vim.cmd, ("%d,%dfold"):format(range[1], range[2]))
      end
    end
  end)

  local blame_buf = vim.api.nvim_win_get_buf(s.blame_win)
  vim.api.nvim_buf_clear_namespace(blame_buf, ns, 0, -1)
  local last = vim.api.nvim_buf_line_count(blame_buf)
  for lnum, count in pairs(shape.filler) do
    if lnum <= last then
      local blanks = {}
      for _ = 1, count do
        blanks[#blanks + 1] = { { " ", "NonText" } }
      end
      vim.api.nvim_buf_set_extmark(blame_buf, ns, lnum - 1, 0, {
        virt_lines = blanks,
        virt_lines_above = true,
      })
    end
  end
end

local function resync()
  local s = state
  if not s then
    return
  end
  if not (vim.api.nvim_win_is_valid(s.code_win) and vim.api.nvim_win_is_valid(s.blame_win)) then
    return M.detach()
  end
  if vim.api.nvim_win_get_buf(s.code_win) ~= s.code_buf then
    return -- paused during a blame-stack push (see sync_views)
  end
  local shape = capture_shape(s.code_win)
  if shape.fingerprint == s.fingerprint then
    return
  end
  s.fingerprint = shape.fingerprint
  apply_shape(shape)
end

---Trailing-edge debounce: each trigger restarts the timer.
local function schedule_resync()
  if state then
    state.timer:start(50, 0, vim.schedule_wrap(resync))
  end
end

---Couple the blame and code windows (a 1:1 line mapping, so a view copy).
---The blame window can't use vim's native binds for this: toward the other
---diff panes those sync by raw line numbers — no diff translation — which
---walks their cursors and over-scrolls them through added/removed regions.
---So the blame window is bind-silent and this runs on cursor/scroll events.
local function sync_views()
  local s = state
  if not s then
    return
  end
  if not (vim.api.nvim_win_is_valid(s.code_win) and vim.api.nvim_win_is_valid(s.blame_win)) then
    return
  end
  -- A blame-stack push swaps the code window to a historical scratch
  -- buffer, but the window still belongs to diffview — driving it while it
  -- holds a foreign buffer provokes diffview's layout recovery and mangles
  -- the tab. Pause the mirror until the pop restores the original buffer.
  if vim.api.nvim_win_get_buf(s.code_win) ~= s.code_buf then
    return
  end
  local cur = vim.api.nvim_get_current_win()
  if cur == s.blame_win then
    -- Browsing blame: drive the code window; its native diff-aware binds
    -- then scroll the other panes (syncbind), whose cursors stay put.
    local view = vim.api.nvim_win_call(s.blame_win, vim.fn.winsaveview)
    vim.api.nvim_win_call(s.code_win, function()
      vim.fn.winrestview({ lnum = view.lnum, topline = view.topline })
      vim.cmd("syncbind")
    end)
  else
    -- Moving in a diff pane: native binds already updated the code window;
    -- mirror its view onto the blame window.
    local view = vim.api.nvim_win_call(s.code_win, vim.fn.winsaveview)
    vim.api.nvim_win_call(s.blame_win, function()
      vim.fn.winrestview({ lnum = view.lnum, topline = view.topline })
    end)
  end
end

function M.detach()
  local s = state
  if not s then
    return
  end
  state = nil
  s.timer:stop()
  if not s.timer:is_closing() then
    s.timer:close()
  end
  pcall(vim.api.nvim_del_augroup_by_id, s.augroup)
  if vim.api.nvim_win_is_valid(s.blame_win) then
    vim.api.nvim_buf_clear_namespace(vim.api.nvim_win_get_buf(s.blame_win), ns, 0, -1)
    vim.api.nvim_win_call(s.blame_win, function()
      pcall(vim.cmd, "normal! zE")
    end)
  end
end

local function attach()
  local view = require("blame").last_opened_view
  if not (view and view.blame_window and view.original_window) then
    return
  end
  local code_win, blame_win = view.original_window, view.blame_window
  if not (vim.api.nvim_win_is_valid(code_win) and vim.api.nvim_win_is_valid(blame_win)) then
    return
  end
  if not vim.wo[code_win].diff then
    return
  end
  M.detach()
  state = {
    code_win = code_win,
    code_buf = vim.api.nvim_win_get_buf(code_win),
    blame_win = blame_win,
    timer = uv.new_timer(),
    augroup = vim.api.nvim_create_augroup("sf_blame_diff_mirror_active", { clear = true }),
  }

  -- The blame window is a split off the diff window, so it inherits the
  -- window-local diff and fold options; make it a plain window whose folds
  -- we own. Empty foldtext keeps the folded blame line's text visible.
  vim.wo[blame_win].diff = false
  vim.wo[blame_win].foldmethod = "manual"
  vim.wo[blame_win].foldenable = true
  vim.wo[blame_win].foldtext = ""

  -- Take the blame window out of vim's native binds entirely (blame.nvim
  -- turns both on); sync_views() couples it to the code window instead.
  -- The diff panes keep their native diff-aware binds with each other.
  vim.wo[blame_win].scrollbind = false
  vim.wo[blame_win].cursorbind = false

  state.tab = vim.api.nvim_win_get_tabpage(code_win)
  vim.api.nvim_create_autocmd("WinScrolled", {
    group = state.augroup,
    pattern = { tostring(code_win), tostring(blame_win) },
    callback = function()
      sync_views()
      schedule_resync()
    end,
  })
  -- Fold toggles fire no event of their own; cursor activity in the blame
  -- window or any diff pane of the tab is the fallback signal (global
  -- pattern — the windows can show different buffers after a blame-stack
  -- push, so buffer-scoping breaks).
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorHold" }, {
    group = state.augroup,
    callback = function()
      local s = state
      if not s then
        return
      end
      local cur = vim.api.nvim_get_current_win()
      if cur == s.blame_win or (vim.wo[cur].diff and vim.api.nvim_win_get_tabpage(cur) == s.tab) then
        sync_views()
        schedule_resync()
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = state.augroup,
    pattern = { tostring(code_win), tostring(blame_win) },
    callback = function()
      vim.schedule(M.detach)
    end,
  })

  resync()
  sync_views()
end

function M.setup()
  local group = vim.api.nvim_create_augroup("sf_blame_diff_mirror", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "BlameViewOpened",
    callback = function(ev)
      -- The event fires mid-open, right after the blame window is created
      -- but before its content and window options exist; defer past that.
      if ev.data == "window" then
        vim.schedule(attach)
      end
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "BlameViewClosed",
    callback = M.detach,
  })
end

return M
