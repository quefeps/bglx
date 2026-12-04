-- bglx logging.
--
-- Default behaviour is deliberately quiet: lines go into a small in-memory
-- buffer and nowhere else. That keeps the loader out of logcat and out of the
-- game's own Lua log unless the user asks for chatter with --verbose.
--
-- Nothing here writes a file until dump() is called. That matters for the
-- "what does this touch?" question: a normal boot does no disk I/O.

local util = require("client.bglx.util")

local M = {}

local PREFIX = "[bglx]"
local MAX_LINES = 240
local lines = {}
local verbose = false
local counts = { info = 0, warn = 0, error = 0, debug = 0 }
local sinks = {}

local function trim_old()
  while #lines > MAX_LINES do
    table.remove(lines, 1)
  end
end

local function emit(level, message)
  local line = string.format("%s %-5s %s", PREFIX, level:upper(), message)
  lines[#lines + 1] = line
  trim_old()
  counts[level] = (counts[level] or 0) + 1

  if verbose then
    -- Lib.log is the engine's logger. Keep each sink separate so one broken
    -- logger can't stop the others.
    pcall(function()
      if Lib and type(Lib.log) == "function" then Lib.log(line) end
    end)
    pcall(function() print(line) end)
  end

  for _, sink in ipairs(sinks) do
    pcall(sink, level, message, line)
  end
end

function M.write(level, fmt, ...)
  level = level or "info"
  local ok, message = pcall(util.format, fmt, ...)
  if not ok then message = tostring(fmt) end
  emit(level, tostring(message))
end

function M.debug(fmt, ...) M.write("debug", fmt, ...) end
function M.info(fmt, ...) M.write("info", fmt, ...) end
function M.warn(fmt, ...) M.write("warn", fmt, ...) end
function M.error(fmt, ...) M.write("error", fmt, ...) end

function M.set_verbose(value)
  verbose = value and true or false
end

function M.is_verbose()
  return verbose
end

function M.add_sink(fn)
  if type(fn) == "function" then
    sinks[#sinks + 1] = fn
    return function()
      for index, current in ipairs(sinks) do
        if current == fn then
          table.remove(sinks, index)
          return
        end
      end
    end
  end
end

function M.counts()
  return util.copy(counts)
end

function M.recent(count)
  count = math.max(1, tonumber(count) or 20)
  local out = {}
  local first = math.max(1, #lines - count + 1)
  for index = first, #lines do out[#out + 1] = lines[index] end
  return out
end

-- Write the current buffer somewhere. Not called on boot. Returns true when
-- the file could be opened, false otherwise (a missing sdcard is not fatal).
function M.dump(path)
  if type(path) ~= "string" or path == "" then return false end
  local ok = pcall(function()
    local file = io.open(path, "a")
    if not file then error("open failed") end
    file:write(string.format("--- %s ---\n", os.date("%Y-%m-%d %H:%M:%S")))
    for _, line in ipairs(lines) do file:write(line, "\n") end
    file:close()
  end)
  return ok
end

function M.clear()
  lines = {}
  counts = { info = 0, warn = 0, error = 0, debug = 0 }
end

return M
