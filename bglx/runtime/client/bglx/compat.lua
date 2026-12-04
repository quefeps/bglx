-- Engine2 compatibility layer.
--
-- Everything in this file is allowed to be game/build specific. If a new
-- engine2 game resolves modules differently, names its timer object
-- differently, or expects a different sendPacket signature, fix it here and
-- leave the rest of bglx alone.
--
-- The names below are the ones in the 3.33.1 engine tree:
--   World.Timer(ticks, fn) / World.LightTimer(name, ticks, fn)
--   Lib.subscribeKeyDownEvent("key.f1", fn)
--   Player:sendPacket(packet, resp)
--   T(Lib, "LuaTimer") / global LuaTimer
--
-- What is *not* here: GUI element type names. Those live in ui.lua because
-- they are also per-build, but they are already handled by trying a list.

local M = {}

-- The engine exposes the local player as the global Me. Some builds make it a
-- table, some userdata; checking against nil is enough for readiness.
function M.player()
  return Me
end

function M.world()
  return World
end

function M.is_ready()
  if type(World) ~= "table" or type(Lib) ~= "table" then return false end
  if World.CurWorld == nil then return false end
  if Me == nil or type(Me.sendPacket) ~= "function" then return false end
  return true
end

-- core.lua points this at the quiet buffer. Timer callbacks are user code;
-- an error should not turn into a logcat line unless --verbose was asked for.
M.on_error = function() end

-- Lib.subscribeKeyDownEvent returns (unbindFn, bindID). Keeping the unbind is
-- what lets a key handle actually stop receiving events.
function M.on_key(key, fn)
  if type(key) ~= "string" or key == "" then return false end
  if type(fn) ~= "function" then return false end
  if type(Lib) ~= "table" or type(Lib.subscribeKeyDownEvent) ~= "function" then
    return false
  end
  local ok, unbind = pcall(Lib.subscribeKeyDownEvent, key, fn)
  if not ok then return false end
  return true, type(unbind) == "function" and unbind or nil
end

function M.send_packet(packet, resp)
  local player = Me
  if player == nil then return false end
  local fn = player.sendPacket
  if type(fn) ~= "function" then return false end
  local ok = pcall(fn, player, packet, resp)
  return ok
end

-- Prefer the engine's LuaTimer object. It is exposed both as a native global
-- and through T(Lib, "LuaTimer"), depending on the build.
local function lua_timer()
  local timer
  pcall(function() timer = T(Lib, "LuaTimer") end)
  if type(timer) ~= "table" and type(timer) ~= "userdata" then
    timer = rawget(_G, "LuaTimer")
  end
  if timer == nil then return nil end
  local ok, schedule = pcall(function() return timer.scheduleTimer end)
  if not (ok and type(schedule) == "function") then return nil end
  return timer
end

-- Schedule on the engine timer. Returns a handle with cancel().
--
-- LuaTimer:cancel(key) and World.Timer's returned function both work, so this
-- is a real cancellation, not just a flag checked inside the callback.
function M.timer(ms, fn, repeat_)
  ms = math.max(1, math.floor(tonumber(ms) or 1))
  local handle = { cancelled = false }

  local timer = lua_timer()
  if timer then
    local key
    local function tick()
      if handle.cancelled then return end
      local ok, err = pcall(fn)
      if not ok then pcall(M.on_error, err) end
    end
    local ok = pcall(function()
      key = timer:scheduleTimer(tick, ms, repeat_ and -1 or 1)
    end)
    if ok and key then
      handle.key = key
      function handle.cancel()
        handle.cancelled = true
        pcall(function() timer:cancel(key) end)
      end
      return handle
    end
  end

  -- World.Timer is in logic ticks (20 Hz = 50 ms). It returns a cancel
  -- function. Repeating timers reschedule themselves because World.Timer is
  -- one-shot.
  if type(World) == "table" and type(World.Timer) == "function" then
    local frames = math.max(1, math.floor(ms / 50))
    local cancel
    local function tick()
      if handle.cancelled then return end
      local ok, err = pcall(fn)
      if not ok then pcall(M.on_error, err) end
      if repeat_ and not handle.cancelled then
        local ok_schedule, next_cancel = pcall(function() return World.Timer(frames, tick) end)
        if ok_schedule then cancel = next_cancel end
      end
    end
    local ok, first_cancel = pcall(function() return World.Timer(frames, tick) end)
    if ok then
      cancel = first_cancel
      function handle.cancel()
        handle.cancelled = true
        if type(cancel) == "function" then pcall(cancel) end
      end
      return handle
    end
  end

  if type(World) == "table" and type(World.LightTimer) == "function" then
    local frames = math.max(1, math.floor(ms / 50))
    local name = "bglx_" .. tostring(os.time()) .. "_" .. tostring(math.random(1, 1000000000))
    local cancel
    local function tick()
      if handle.cancelled then return end
      local ok, err = pcall(fn)
      if not ok then pcall(M.on_error, err) end
      if repeat_ and not handle.cancelled then
        local ok_schedule, next_cancel = pcall(function() return World.LightTimer(name, frames, tick) end)
        if ok_schedule then cancel = next_cancel end
      end
    end
    local ok, first_cancel = pcall(function() return World.LightTimer(name, frames, tick) end)
    if ok then
      cancel = first_cancel
      function handle.cancel()
        handle.cancelled = true
        if type(cancel) == "function" then pcall(cancel) end
      end
      return handle
    end
  end

  return handle
end

-- Feed the engine a packet keyed by the usual { pid = "Name", ... } shape.
function M.packet_id(packet)
  if type(packet) ~= "table" then return nil end
  return packet.pid or packet.protocol or packet.name
end

return M
