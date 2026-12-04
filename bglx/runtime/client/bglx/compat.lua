-- Engine2 compatibility layer.
--
-- Everything in this file is allowed to be game/build specific. If a new
-- engine2 game resolves modules differently, names its timer object
-- differently, or expects a different sendPacket signature, fix it here and
-- leave the rest of bglx alone.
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
  if type(World) ~= "table" then return false end
  if type(Lib) ~= "table" then return false end
  if Me == nil then return false end
  return true
end

function M.log_line(line)
  pcall(function()
    if Lib and type(Lib.log) == "function" then Lib.log(line) end
  end)
  pcall(function() print(line) end)
end

-- Subscribe to a key. Engine2 uses Lib.subscribeKeyDownEvent("key.name", fn).
-- Returns true when the subscription was accepted.
function M.on_key(key, fn)
  if type(key) ~= "string" or key == "" then return false end
  if type(fn) ~= "function" then return false end
  if type(Lib) ~= "table" or type(Lib.subscribeKeyDownEvent) ~= "function" then
    return false
  end
  local ok = pcall(Lib.subscribeKeyDownEvent, key, fn)
  return ok
end

function M.send_packet(packet)
  local player = Me
  if player == nil then return false end
  local fn = player.sendPacket
  if type(fn) ~= "function" then return false end
  local ok = pcall(fn, player, packet)
  return ok
end

local function lua_timer()
  if type(Lib) ~= "table" then return nil end
  local timer
  pcall(function() timer = T(Lib, "LuaTimer") end)
  if type(timer) == "table" and type(timer.scheduleTimer) == "function" then
    return timer
  end
  return nil
end

local function world_timer(ms, fn, repeat_)
  if type(World) ~= "table" then return false end
  local frames = math.max(1, math.floor((tonumber(ms) or 0) / 50))

  if type(World.Timer) == "function" then
    local function tick()
      local ok, err = pcall(fn)
      if not ok then
        pcall(function() M.log_line("[bglx] timer error: " .. tostring(err)) end)
      end
      if repeat_ then
        pcall(function() World.Timer(frames, tick) end)
      end
    end
    local ok = pcall(function() World.Timer(frames, tick) end)
    return ok
  end

  if type(World.LightTimer) == "function" then
    local key = "bglx_" .. tostring(os.time()) .. "_" .. tostring(math.random(1, 1e9))
    local function tick()
      local ok, err = pcall(fn)
      if not ok then
        pcall(function() M.log_line("[bglx] timer error: " .. tostring(err)) end)
      end
      if repeat_ then
        pcall(function() World.LightTimer(key, frames, tick) end)
      end
    end
    local ok = pcall(function() World.LightTimer(key, frames, tick) end)
    return ok
  end

  return false
end

-- Schedule on the engine timer. Returns a handle with cancel(); cancellation is
-- cooperative because some engine timers cannot actually be removed.
function M.timer(ms, fn, repeat_)
  ms = math.max(1, math.floor(tonumber(ms) or 1))
  local handle = { cancelled = false }
  function handle.cancel() handle.cancelled = true end

  local timer = lua_timer()
  if timer then
    local function tick()
      if handle.cancelled then return end
      local ok, err = pcall(fn)
      if not ok then
        pcall(function() M.log_line("[bglx] timer error: " .. tostring(err)) end)
      end
    end
    local ok = pcall(function()
      timer:scheduleTimer(tick, ms, repeat_ and -1 or 1)
    end)
    if ok then return handle end
  end

  -- World.Timer repeats need a recursive tick, so wrap the callback.
  if type(World) == "table" and type(World.Timer) == "function" then
    local frames = math.max(1, math.floor(ms / 50))
    local function tick()
      if handle.cancelled then return end
      local ok, err = pcall(fn)
      if not ok then
        pcall(function() M.log_line("[bglx] timer error: " .. tostring(err)) end)
      end
      if repeat_ and not handle.cancelled then
        pcall(function() World.Timer(frames, tick) end)
      end
    end
    local ok = pcall(function() World.Timer(frames, tick) end)
    if ok then return handle end
  end

  world_timer(ms, fn, repeat_)
  return handle
end

-- Feed the engine a packet keyed by the usual { pid = "Name", ... } shape.
function M.packet_id(packet)
  if type(packet) ~= "table" then return nil end
  return packet.pid or packet.protocol or packet.name
end

return M
