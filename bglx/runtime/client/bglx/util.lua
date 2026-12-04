-- Small helpers used across bglx. Kept dependency-free on purpose: this file
-- runs inside the game, not in a normal Lua install, so the only things we can
-- assume are Lua 5.3 and whatever the engine has already loaded.

local M = {}

M.unpack = table.unpack or unpack

function M.pack(...)
  return { n = select("#", ...), ... }
end

-- pcall without losing the reason it failed. Callers that only care about
-- "did it work" can ignore the second return value.
function M.attempt(fn, ...)
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  return nil, a
end

function M.is_callable(value)
  return type(value) == "function"
end

-- Call obj:name(...) if the method exists and is a function. Returns nil when
-- the engine build doesn't have it; that is normal, not an error.
function M.method(obj, name, ...)
  if obj == nil then return nil end
  local fn = obj[name]
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, obj, ...)
  if ok then return a, b end
  return nil, a
end

-- Set a property through a setter such as SetText / SetVisible. Using a setter
-- is safer than assigning fields, because engine widgets are often userdata.
function M.setter(obj, name, ...)
  if obj == nil then return false end
  local fn = obj[name]
  if type(fn) ~= "function" then return false end
  return pcall(fn, obj, ...)
end

function M.format(fmt, ...)
  if select("#", ...) == 0 then
    return tostring(fmt)
  end
  local ok, out = pcall(string.format, fmt, ...)
  return ok and out or tostring(fmt)
end

function M.trim(value)
  return (tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.split(text, sep)
  local out = {}
  if text == nil or text == "" then return out end
  sep = sep or "%s+"
  for piece in tostring(text):gmatch("([^" .. sep .. "]+)") do
    out[#out + 1] = piece
  end
  return out
end

function M.copy(source)
  local out = {}
  if source then
    for key, value in pairs(source) do out[key] = value end
  end
  return out
end

function M.size(tbl)
  local count = 0
  for _ in pairs(tbl or {}) do count = count + 1 end
  return count
end

function M.clamp(value, low, high)
  if value < low then return low end
  if value > high then return high end
  return value
end

return M
