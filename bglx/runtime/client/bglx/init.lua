-- bglx entry point.
--
-- Engine2 auto-loads lua/client/<name>/init.lua from the map package. Because
-- this file is only an entry point, the game's own lua/main.lua never has to be
-- decompiled or recompiled. That is the whole trick.

-- The same directory can be scanned by the server plugin manager. bglx is a
-- client-side loader; do nothing there.
if World ~= nil and World.isClient == false then
  return nil
end

local existing = rawget(_G, "bglx")
if existing and existing.name == "bglx" then
  return existing
end

local ok, core = pcall(require, "client.bglx.core")
if not ok then
  -- Keep boot failures out of the game's normal output unless something has
  -- already enabled verbose logging. Lib may not exist this early.
  pcall(function()
    if Lib and type(Lib.log) == "function" then
      Lib.log("[bglx] boot failed: " .. tostring(core))
    end
  end)
  return nil
end

return core
