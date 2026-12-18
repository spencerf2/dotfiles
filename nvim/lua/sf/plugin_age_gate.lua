-- Minimum-age gate for lazy.nvim checkouts.
--
-- lazy.nvim moves a plugin to its branch HEAD, or to the newest tag matching a
-- `version` range, so an update or fresh install would check out whatever was
-- pushed minutes ago. This patches the two places where lazy decides what to
-- check out, so nothing younger than `min_age_hours` reaches the working tree:
--
--   * Git.get_target, the commit an update or fresh clone checks out. A young
--     branch HEAD is replaced by the newest first-parent commit that is old
--     enough; a young tag by the newest tag in range that is old enough. When
--     nothing old enough is newer than what is installed, the installed commit
--     stays.
--   * the clone task, which gets --no-checkout followed by a checkout of the
--     gated commit, so young files never touch disk.
--
-- Explicit `commit` pins pass through untouched.
--
-- Fail-closed: if lazy.nvim's internals no longer look as expected, every
-- checkout errors instead of silently running ungated.
--
-- Commit and tag dates are set by whoever pushes, so this catches hasty or
-- compromised pushes noticed within the window, not a backdated one.

local M = {}

M.min_age_hours = 7 * 24

local Git, Semver, Config -- lazy.nvim internals, required only once an operation starts so startup does not load them
local held = {} ---@type table<string, string>  plugin name -> what the gate did

local function git(dir, ...)
  local args = { "git", "-C", dir, ... }
  local res = vim.system(args, { text = true }):wait()
  if res.code ~= 0 then
    error(("plugin age gate: %s failed: %s"):format(table.concat(args, " "), vim.trim(res.stderr or "")))
  end
  return vim.trim(res.stdout)
end

local function commit_time(dir, commit)
  return tonumber(git(dir, "log", "-1", "--format=%ct", commit))
end

---When the tag was made or when its commit was made, whichever is later.
local function tag_time(dir, tag)
  local out = git(dir, "for-each-ref", "--format=%(taggerdate:unix) %(*committerdate:unix)%(committerdate:unix)", "refs/tags/" .. tag)
  local latest = 0
  for n in out:gmatch("%d+") do
    latest = math.max(latest, tonumber(n))
  end
  assert(latest > 0, "plugin age gate: no date for tag " .. tag .. " in " .. dir)
  return latest
end

local function hours_old(time)
  return math.floor((os.time() - time) / 3600)
end

---The gate window as "7d" or "36h".
local function window()
  return M.min_age_hours % 24 == 0 and (M.min_age_hours / 24) .. "d" or M.min_age_hours .. "h"
end

local function describe(dir, commit)
  return commit:sub(1, 7) .. " from " .. os.date("%b %d", commit_time(dir, commit))
end

---True unless `commit` is already part of the installed history.
local function newer_than_installed(dir, commit, installed)
  return vim.system({ "git", "-C", dir, "merge-base", "--is-ancestor", commit, installed }):wait().code ~= 0
end

---The installed commit, or nil right after a --no-checkout clone, when HEAD
---already points at the young commit but nothing is on disk.
local function installed_commit(plugin)
  return not plugin._.cloned and Git.info(plugin.dir).commit or nil
end

local function note(plugin, what)
  -- lazy resolves targets again after the checkout to count pending updates,
  -- so only the first answer in an operation is the one that decided anything.
  held[plugin.name] = held[plugin.name] or what
end

local function keep_installed(plugin, target, newest, installed)
  if not installed then
    error(("plugin age gate: %s has nothing older than %s to install"):format(plugin.name, window()))
  end
  note(plugin, newest .. ", nothing newer is old enough, kept " .. describe(plugin.dir, installed))
  return { branch = target.branch, commit = installed }
end

local function gated_branch_target(plugin, target)
  local dir, cutoff = plugin.dir, os.time() - M.min_age_hours * 3600
  local head_time = commit_time(dir, target.commit)
  if head_time <= cutoff then
    return target
  end
  local newest = ("HEAD is %dh old"):format(hours_old(head_time))
  local installed = installed_commit(plugin)
  local eligible = git(dir, "rev-list", "-1", "--first-parent", "--before=@" .. cutoff, target.commit)
  if eligible ~= "" and (not installed or newer_than_installed(dir, eligible, installed)) then
    note(plugin, newest .. ", took " .. describe(dir, eligible) .. " instead")
    return { branch = target.branch, commit = eligible }
  end
  return keep_installed(plugin, target, newest, installed)
end

local function gated_tag_target(plugin, target)
  local dir, cutoff = plugin.dir, os.time() - M.min_age_hours * 3600
  local newest_time = tag_time(dir, target.tag)
  if newest_time <= cutoff then
    return target
  end
  local newest = ("newest tag %s is %dh old"):format(target.tag, hours_old(newest_time))
  local installed = installed_commit(plugin)
  local eligible = {}
  if target.version then -- a range; an explicit `tag` has no other tag to fall back to
    for _, v in ipairs(Git.get_versions(dir, plugin.version or Config.options.defaults.version)) do
      if tag_time(dir, v.tag) <= cutoff then
        eligible[#eligible + 1] = v
      end
    end
  end
  local last = Semver.last(eligible)
  if last then
    local commit = Git.ref(dir, "tags/" .. last.tag)
    if not installed or newer_than_installed(dir, commit, installed) then
      note(plugin, newest .. ", took " .. last.tag .. " instead")
      return { branch = target.branch, version = last, tag = last.tag, commit = commit }
    end
  end
  return keep_installed(plugin, target, newest, installed)
end

local function wrap_get_target()
  local orig = Git.get_target
  Git.get_target = function(plugin)
    local target = orig(plugin)
    if plugin._.is_local or plugin.pin or plugin.commit then
      return target
    end
    if target.tag then
      return gated_tag_target(plugin, target)
    end
    return gated_branch_target(plugin, target)
  end
end

---Runs lazy's own clone task with --no-checkout added to the clone command and
---the gated checkout run right after it. lazy's checkout task skips the checkout
---when HEAD already matches the target, so the tree has to be populated here.
local function wrap_clone(task_git)
  local orig_run = task_git.clone.run
  task_git.clone.run = function(self)
    local orig_spawn = self.spawn
    self.spawn = function(task, cmd, opts)
      local is_clone = cmd == "git" and opts.args[1] == "clone"
      if is_clone then
        table.insert(opts.args, 2, "--no-checkout")
      end
      local ok = orig_spawn(task, cmd, opts)
      if is_clone and task.plugin._.cloned then
        local plugin = task.plugin
        local target = assert(Git.get_target(plugin))
        orig_spawn(task, "git", { args = { "checkout", "--progress", target.commit }, cwd = plugin.dir })
        if plugin.submodules ~= false then
          orig_spawn(task, "git", { args = { "submodule", "update", "--init", "--recursive" }, cwd = plugin.dir })
        end
      end
      return ok
    end
    return orig_run(self)
  end
end

local wrapped = false

local function wrap()
  held = {}
  if wrapped then
    return
  end
  wrapped = true
  local ok, err = pcall(function()
    Git = require("lazy.manage.git")
    Semver = require("lazy.manage.semver")
    Config = require("lazy.core.config")
    local task_git = require("lazy.manage.task.git")
    assert(type(Git.get_target) == "function", "lazy.manage.git.get_target is missing")
    assert(type(task_git.clone.run) == "function", "lazy.manage.task.git.clone.run is missing")
    wrap_get_target()
    wrap_clone(task_git)
  end)
  if not ok then
    require("lazy.manage.git").get_target = function()
      error("plugin age gate: refusing to check out anything, lazy.nvim internals changed: " .. tostring(err))
    end
    vim.notify("plugin age gate: " .. tostring(err), vim.log.levels.ERROR)
  end
end

local function report()
  local lines = {}
  for name, what in pairs(held) do
    lines[#lines + 1] = name .. ": " .. what
  end
  held = {}
  if #lines > 0 then
    table.sort(lines)
    vim.notify("Plugin age gate (" .. window() .. "):\n" .. table.concat(lines, "\n"), vim.log.levels.WARN)
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("sf_plugin_age_gate", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    -- The check too, so the "updates available" count only includes commits old enough to take.
    pattern = { "LazyInstallPre", "LazyUpdatePre", "LazySyncPre", "LazyRestorePre", "LazyCheckPre" },
    callback = wrap,
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = { "LazyInstall", "LazyUpdate", "LazySync" },
    callback = report,
  })
  -- A restore checks out the lockfile's commits, so the gate's answers for it decided nothing.
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "LazyRestore",
    callback = function()
      held = {}
    end,
  })
end

return M
