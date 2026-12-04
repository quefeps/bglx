-- bglx core.
--
-- Loaded by lua/client/bglx/init.lua. The job here is deliberately small:
--   * wait until the engine has World/Lib/Me
--   * expose a stable Lua API (keys, timers, events, hooks, packets, GUI)
--   * load scripts from client.bglx.scripts.*
--   * stay out of the way when nothing uses an API
--
-- Game-specific bits live in compat.lua and ui.lua. Engine2 does not change
-- much between games, but the bits that do are all in those two files.

local util = require("client.bglx.util")
local log = require("client.bglx.log")
local events = require("client.bglx.events")
local compat = require("client.bglx.compat")
local UI = require("client.bglx.ui")
local external = require("client.bglx.external")
local ok_executor, executor = pcall(require, "client.bglx.executor")
if not ok_executor then executor = nil end

local build = {
  version = "0.1.0",
  game = "unknown",
  menu = true,
  verbose = false,
  external = true,
}

local ok_build, generated = pcall(require, "client.bglx.build")
if ok_build and type(generated) == "table" then
  for key, value in pairs(generated) do build[key] = value end
end

local ok_profiles, profiles = pcall(require, "client.bglx.profiles")
if not ok_profiles or type(profiles) ~= "table" then
  profiles = {}
end

log.set_verbose(build.verbose)
events.on_error = function(message) log.error(message) end
compat.on_error = function(err) log.error("timer error: %s", tostring(err)) end

local x = {
  name = "bglx",
  version = tostring(build.version),
  game = tostring(build.game),
  vector = tostring(build.vector or "plugin"),
  vectors = require("client.bglx.vectors"),
  profile = profiles[tostring(build.game)] or {
    title = tostring(build.game),
    archetype = "unknown",
    entry = "unknown",
    flags = {},
  },
  profiles = profiles,
  author = "quefep",
  discord = "https://discord.gg/KWumB8hkBp",
  build = build,
  ui = UI,
  external = external,
  executor = executor,
  events = events,
  _compat = compat,
  _events = events,
  toggles = {},
  actions = {},
  _loading_external = false,
  _external_keys = {},
  _external_handles = {},
}

local function track_external(handle)
  if x._loading_external and handle then
    x._external_handles[#x._external_handles + 1] = handle
  end
  return handle
end

-- bglx.log("text") is the common case, but bglx.log.recent() still works.
x.log = setmetatable({}, {
  __index = log,
  __call = function(_, fmt, ...) log.info(fmt, ...) end,
})
x.warn = log.warn
x.error = log.error
x.debug = log.debug
x.dump_logs = log.dump

-- Global name used by scripts. There is exactly one loader instance; a second
-- require of init.lua returns this table instead of booting again.
--
-- engine2 sets a strict metatable on _G (common/preload.lua) where __newindex
-- throws on an undeclared global. rawset is the sanctioned escape hatch and is
-- also what Lib.declare uses internally.
rawset(_G, "bglx", x)

local ready = false
local ui_ready = false
local boot_attempts = 0
local ready_queue = {}
local ui_queue = {}
local scripts_loaded = false

local function flush(queue)
  while #queue > 0 do
    local fn = table.remove(queue, 1)
    pcall(fn)
  end
end

-- ---------------------------------------------------------------- scheduling

function x.after(ms, fn)
  if type(fn) ~= "function" then return nil end
  return compat.timer(ms, fn, false)
end

function x.every(ms, fn)
  if type(fn) ~= "function" then return nil end
  return compat.timer(ms, fn, true)
end

x.timer = x.every
x.delay = x.after

-- ------------------------------------------------------------------- scripts

-- Run a chunk from a string. Useful for the executor path and for debugging.
-- Errors are caught and logged; one bad script should not kill the loader.
function x.script(source, name)
  if type(source) ~= "string" then return nil, "source must be a string" end
  local chunk_name = "@" .. tostring(name or "bglx-script")
  local chunk, err = load(source, chunk_name, "bt", _ENV)
  if not chunk then
    log.error("script %s did not compile: %s", chunk_name, tostring(err))
    return nil, err
  end
  local ok, result = pcall(chunk)
  if not ok then
    log.error("script %s failed: %s", chunk_name, tostring(result))
    return nil, result
  end
  return result
end

function x.load(name)
  local ok, result = pcall(require, name)
  if not ok then
    log.error("module %s failed: %s", tostring(name), tostring(result))
    return nil, result
  end
  return result
end

local function load_scripts()
  if scripts_loaded then return end
  scripts_loaded = true

  local ok, index = pcall(require, "client.bglx.scripts.index")
  if ok and type(index) == "table" then
    for _, entry in ipairs(index) do
      local module = entry
      local label = tostring(entry)
      if type(entry) == "table" then
        module = entry.module or entry.name
        label = entry.name or module
      end
      if type(module) == "string" and module ~= "" then
        local loaded, err = pcall(require, module)
        if not loaded then
          log.error("script %s failed: %s", tostring(label), tostring(err))
        end
      end
    end
  elseif not ok then
    log.debug("script index not present (%s)", tostring(index))
  end

  if build.external ~= false then
    local ok_ext, ext_err = pcall(external.load_all, x)
    if not ok_ext then log.error("external scripts failed: %s", tostring(ext_err)) end
  end

  if build.menu then
    local ok_menu, menu = pcall(require, "client.bglx.menu")
    if ok_menu and type(menu) == "table" then
      local installed, err = pcall(menu.install, x)
      if not installed then log.error("menu install failed: %s", tostring(err)) end
    elseif not ok_menu then
      log.error("menu module failed: %s", tostring(menu))
    end
  end
end

-- ------------------------------------------------------------------ lifecycle

function x.ready(fn)
  if type(fn) ~= "function" then return end
  if ready then
    x.after(1, fn)
  else
    ready_queue[#ready_queue + 1] = fn
  end
end

function x.ui_ready(fn)
  if type(fn) ~= "function" then return end
  if ui_ready then
    x.after(1, fn)
  else
    ui_queue[#ui_queue + 1] = fn
  end
end

local function finish_ready()
  if ready then return end
  ready = true
  log.info("ready (game=%s, version=%s)", x.game, x.version)
  events.emit("ready")
  flush(ready_queue)
  load_scripts()
end

local function poll_ui()
  if ui_ready then return end
  if UI.root() then
    ui_ready = true
    log.info("ui ready")
    events.emit("ui_ready")
    flush(ui_queue)
  else
    compat.timer(100, poll_ui, false)
  end
end

local function boot()
  boot_attempts = boot_attempts + 1
  if compat.is_ready() then
    finish_ready()
    poll_ui()
    return
  end
  if boot_attempts >= 1200 then
    log.warn("gave up waiting for World/Lib/Me after 120s; loading anyway")
    finish_ready()
    poll_ui()
    return
  end
  compat.timer(100, boot, false)
end

-- ---------------------------------------------------------------- key bindings

function x.key(key, fn)
  if type(key) ~= "string" or key == "" then return nil end
  if type(fn) ~= "function" then return nil end

  local handle = { key = key, active = true }
  local function invoke(...)
    if handle.active then return fn(...) end
  end
  local function subscribe()
    if not handle.active then return end
    local ok, unbind = compat.on_key(key, invoke)
    if not ok then
      log.warn("could not bind key %s", key)
    else
      handle.unbind = unbind
    end
  end
  x.ready(subscribe)
  function handle.off()
    handle.active = false
    if handle.unbind then
      pcall(handle.unbind)
      handle.unbind = nil
    end
  end
  if x._loading_external then
    x._external_keys[#x._external_keys + 1] = handle
  end
  return handle
end

-- ------------------------------------------------------------------- registry

local function add_registry(list, item, kind)
  list[#list + 1] = item
  events.emit("registry", kind, item)
  return item
end

-- bglx.toggle("key.f1", "Label", function(on, handle) ... end)
-- key may be nil when the toggle is only meant to be clicked from the menu.
function x.toggle(key, label, fn, opts)
  opts = opts or {}
  local item = {
    kind = "toggle",
    id = tostring(opts.id or label or ("toggle_" .. tostring(#x.toggles + 1))),
    key = key,
    label = tostring(label or opts.id or "toggle"),
    value = opts.default == true,
    fn = fn,
    opts = opts,
  }

  function item:get() return self.value end
  function item:set(value, silent)
    value = value and true or false
    self.value = value
    if not silent and type(self.fn) == "function" then
      local ok, err = pcall(self.fn, value, self)
      if not ok then log.error("toggle %s failed: %s", self.id, tostring(err)) end
    end
    events.emit("changed", self)
    return self.value
  end
  function item:toggle() return self:set(not self.value) end

  item.external = x._loading_external and true or false
  add_registry(x.toggles, item, "toggle")
  if key then item.key_handle = x.key(key, function() item:toggle() end) end
  return item
end

-- bglx.action("key.f2", "Label", function() ... end)
function x.action(key, label, fn, opts)
  opts = opts or {}
  local item = {
    kind = "action",
    id = tostring(opts.id or label or ("action_" .. tostring(#x.actions + 1))),
    key = key,
    label = tostring(label or "action"),
    fn = fn,
    opts = opts,
  }
  function item:run()
    if type(self.fn) == "function" then
      local ok, err = pcall(self.fn, self)
      if not ok then log.error("action %s failed: %s", self.id, tostring(err)) end
    end
    events.emit("changed", self)
  end

  item.external = x._loading_external and true or false
  add_registry(x.actions, item, "action")
  if key then item.key_handle = x.key(key, function() item:run() end) end
  return item
end

-- Turn a surface feature table into bglx toggle/action rows. This is optional:
-- the surface itself stays UI free, and a developer opts in when building a
-- panel.
function x.register_features(features, opts)
  opts = opts or {}
  local out = {}
  for _, feature in ipairs(features or {}) do
    if type(feature) == "table" and type(feature.apply) == "function" then
      local label = feature.label or feature.id or "feature"
      local id = feature.id or label
      if feature.kind == "toggle" then
        out[#out + 1] = x.toggle(feature.key, label, function(on)
          return feature.apply(on)
        end, { default = feature.default, id = id, persist = feature.persist })
      else
        out[#out + 1] = x.action(feature.key, label, function()
          return feature.apply()
        end, { id = id })
      end
    end
  end
  return out
end

-- ---------------------------------------------------------------- generic bus

x.on = function(name, fn)
  return track_external(events.on(name, fn))
end
x.once = function(name, fn)
  return track_external(events.once(name, fn))
end
x.emit = events.emit
x.bind = x.on

local unload_handlers = {}
function x.on_unload(fn)
  if type(fn) == "function" then
    unload_handlers[#unload_handlers + 1] = fn
  end
end

function x.run_unload()
  local snapshot = unload_handlers
  unload_handlers = {}
  for _, fn in ipairs(snapshot) do
    pcall(fn)
  end
end

function x.clear_external_features()
  for index = #x.toggles, 1, -1 do
    local item = x.toggles[index]
    if item.external then
      if item.key_handle then pcall(item.key_handle.off) end
      table.remove(x.toggles, index)
    end
  end
  for index = #x.actions, 1, -1 do
    local item = x.actions[index]
    if item.external then
      if item.key_handle then pcall(item.key_handle.off) end
      table.remove(x.actions, index)
    end
  end
  for _, handle in ipairs(x._external_handles) do
    if type(handle.off) == "function" then
      pcall(handle.off)
    elseif type(handle.restore) == "function" then
      pcall(handle.restore)
    end
  end
  x._external_handles = {}
  for _, handle in ipairs(x._external_keys) do
    pcall(handle.off)
  end
  x._external_keys = {}
  events.emit("registry", "reset", nil)
end

function x.reload_external()
  x.run_unload()
  x.clear_external_features()
  return external.load_all(x)
end

function x.open_executor()
  local module = x.executor
  if not module then
    local ok, loaded = pcall(require, "client.bglx.executor")
    if ok then module = loaded end
  end
  if type(module) == "table" and type(module.open) == "function" then
    return module.open()
  end
  log.error("executor module is not available")
  return nil
end

-- --------------------------------------------------------------------- hooks

-- bglx.hook(table, "method", function(original, self, ...) ... end)
-- The original function is always called with the same arguments; the wrapper
-- may return early, change the result, or call original twice.
function x.hook(target, key, wrapper)
  if target == nil or type(wrapper) ~= "function" then return nil end
  local original = target[key]
  if type(original) ~= "function" then return nil end

  local had_own = false
  pcall(function() had_own = rawget(target, key) ~= nil end)

  local wrapped
  wrapped = function(...)
    return wrapper(original, ...)
  end

  local ok = pcall(function() target[key] = wrapped end)
  if not ok then return nil end

  local handle = { original = original, active = true }
  track_external(handle)
  function handle.restore()
    if not handle.active then return end
    handle.active = false
    pcall(function()
      if target[key] ~= wrapped then return end
      -- If the method came from a prototype, remove the instance copy instead
      -- of pinning the prototype function onto the instance.
      if had_own then
        target[key] = original
      else
        target[key] = nil
      end
    end)
  end
  return handle
end

-- ------------------------------------------------------------------- packets

local send_state = {
  listeners = {},
  targets = {},
  installed = false,
}

local function notify_send(packet, resp)
  for _, entry in ipairs(send_state.listeners) do
    local matches = entry.pid == nil or compat.packet_id(packet) == entry.pid
    if matches then
      local ok, err = pcall(entry.fn, packet, resp)
      if not ok then log.error("send listener failed: %s", tostring(err)) end
    end
  end
end

-- The client Player class is the stable place to hook: Me can be replaced on
-- map load, but a new Me still inherits Player.sendPacket. If the build gives
-- Me its own method, hook that as well.
local function send_targets()
  local out = {}
  local seen = {}
  local function add(target)
    if target == nil then return end
    local fn = target.sendPacket
    if type(fn) ~= "function" then return end
    if seen[target] then return end
    seen[target] = true
    out[#out + 1] = { target = target, original = fn }
  end

  add(Player)
  local player = Me
  if player ~= nil then
    if Player == nil or player.sendPacket ~= Player.sendPacket then
      add(player)
    end
  end
  return out
end

local function install_send_hook()
  if send_state.installed then return end
  if #send_state.listeners == 0 then return end

  for _, entry in ipairs(send_targets()) do
    local original = entry.original
    local wrapped
    wrapped = function(self, packet, resp)
      -- Listeners run before the engine sees the packet so they can edit it.
      notify_send(packet, resp)
      return original(self, packet, resp)
    end
    local ok = pcall(function() entry.target.sendPacket = wrapped end)
    if ok then
      send_state.targets[#send_state.targets + 1] = {
        target = entry.target,
        original = original,
        wrapped = wrapped,
      }
    else
      log.warn("sendPacket is not writable on %s", tostring(entry.target))
    end
  end

  send_state.installed = #send_state.targets > 0
  if not send_state.installed then
    log.warn("no sendPacket target; packet taps disabled")
  end
end

local function uninstall_send_hook()
  if not send_state.installed then return end
  for _, entry in ipairs(send_state.targets) do
    pcall(function()
      if entry.target.sendPacket == entry.wrapped then
        entry.target.sendPacket = entry.original
      end
    end)
  end
  send_state.targets = {}
  send_state.installed = false
end

-- bglx.on_send(fn) or bglx.on_send("pid", fn)
-- The hook is installed only while at least one listener exists. Removing the
-- last listener puts Player.sendPacket / Me.sendPacket back exactly where it
-- was.
function x.on_send(filter, fn)
  if type(filter) == "function" then
    fn = filter
    filter = nil
  end
  if type(fn) ~= "function" then return nil end

  local entry = { fn = fn, pid = type(filter) == "string" and filter or nil }
  send_state.listeners[#send_state.listeners + 1] = entry
  if #send_state.listeners == 1 then x.ready(install_send_hook) end

  local active = true
  local handle = {}
  track_external(handle)
  function handle.off()
    if not active then return end
    active = false
    for index, current in ipairs(send_state.listeners) do
      if current == entry then
        table.remove(send_state.listeners, index)
        break
      end
    end
    if #send_state.listeners == 0 then uninstall_send_hook() end
  end
  return handle
end

x.on_packet = x.on_send

function x.send(packet, resp)
  return compat.send_packet(packet, resp)
end

-- ------------------------------------------------------------------ accessors

x.player = compat.player
x.world = compat.world

function x.diagnostics()
  return {
    ready = ready,
    ui_ready = ui_ready,
    scripts_loaded = scripts_loaded,
    game = x.game,
    archetype = x.profile and x.profile.archetype or "unknown",
    toggles = #x.toggles,
    actions = #x.actions,
    send_listeners = #send_state.listeners,
    send_hooked = send_state.installed,
    send_targets = #send_state.targets,
    log = log.counts(),
  }
end

-- ---------------------------------------------------------------------- start

x.log("bglx %s starting (game=%s)", x.version, x.game)
compat.timer(1, boot, false)

return x
