-- Tiny named-event bus. This is the generic half of bglx.bind(): if something
-- can call emit(), a script can bind to it.

local M = {}

local handlers = {}
local next_id = 0

-- core.lua replaces this with the logger. Keeping it injectable avoids making
-- events depend on log.lua (and makes the unit tests less noisy).
M.on_error = function() end

local function list_for(name)
  local list = handlers[name]
  if not list then
    list = {}
    handlers[name] = list
  end
  return list
end

function M.on(name, fn)
  if type(name) ~= "string" or type(fn) ~= "function" then return nil end
  local list = list_for(name)
  next_id = next_id + 1
  local entry = { id = next_id, fn = fn }
  list[#list + 1] = entry

  local removed = false
  local handle = {}
  function handle.off()
    if removed then return end
    removed = true
    for index, current in ipairs(list) do
      if current == entry then
        table.remove(list, index)
        return
      end
    end
  end
  return handle
end

function M.once(name, fn)
  local handle
  handle = M.on(name, function(...)
    if handle then handle.off() end
    return fn(...)
  end)
  return handle
end

function M.emit(name, ...)
  local list = handlers[name]
  if not list or #list == 0 then return 0 end
  -- Copy first: a handler is allowed to add or remove handlers while running.
  local snapshot = {}
  for index, entry in ipairs(list) do snapshot[index] = entry end

  local called = 0
  for _, entry in ipairs(snapshot) do
    local ok, err = pcall(entry.fn, ...)
    if ok then
      called = called + 1
    else
      pcall(M.on_error, string.format("handler for %s failed: %s", name, tostring(err)))
    end
  end
  return called
end

function M.clear(name)
  if name == nil then
    handlers = {}
  else
    handlers[name] = nil
  end
end

function M.count(name)
  local list = handlers[name]
  return list and #list or 0
end

return M
