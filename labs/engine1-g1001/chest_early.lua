-- g1001 early-chest experiment.
--
-- This is the second script, not the first. Run probe.lua first and use its
-- output to fill in OPEN_CALL if the client exposes a callable openChest.
--
-- Defaults are deliberately conservative:
--   * ATTEMPT_OPEN = false  -> only find a chest and move the local player
--   * pcall around every native call
--   * no packet is sent directly
--
-- To test the actual interaction, set ATTEMPT_OPEN = true and choose the call
-- shape that the probe showed. Keep the room private and local while testing.

local ATTEMPT_OPEN = false
local CHEST_ID = 54
local SEARCH_RADIUS = 24

local PREFIX = "[bglx-e1-chest]"
local LOG_PATHS = {
  "/sdcard/Android/data/com.sandboxol.blockymods.channel.official/files/bglx-e1.log",
  "/storage/emulated/0/Android/data/com.sandboxol.blockymods.channel.official/files/bglx-e1.log",
}

local function log(line)
  print(PREFIX .. " " .. line)
  for _, path in ipairs(LOG_PATHS) do
    local file = io.open(path, "a")
    if file then
      file:write(os.date("%Y-%m-%d %H:%M:%S ") .. line .. "\n")
      file:close()
      return
    end
  end
end

local function nearest_chest()
  local player = Game and Game:getPlayer()
  if not player then return nil end
  local position = player:getPosition(0)
  if not position then return nil end
  local px, py, pz = math.floor(position.x), math.floor(position.y), math.floor(position.z)
  local best = nil
  for x = px - SEARCH_RADIUS, px + SEARCH_RADIUS do
    for y = py - 8, py + 8 do
      for z = pz - SEARCH_RADIUS, pz + SEARCH_RADIUS do
        if World:getBlockId(VectorUtil.newVector3i(x, y, z)) == CHEST_ID then
          local dx, dy, dz = x - position.x, y - position.y, z - position.z
          local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
          if not best or distance < best.distance then
            best = { x = x, y = y, z = z, distance = distance }
          end
        end
      end
    end
  end
  return best, position
end

local function move_to(best)
  local player = Game and Game:getPlayer()
  if not player then return false, "no player" end
  local target = VectorUtil.newVector3(best.x + 0.5, best.y + 1.0, best.z + 0.5)
  local ok, err = pcall(function() player:setPosition(target) end)
  if not ok then return false, tostring(err) end
  return true
end

-- Candidate call shapes. Leave the one that matches the probe result and set
-- ATTEMPT_OPEN = true. Do not enable several at once.
local function open_chest(best)
  local blockman = Blockman and Blockman.Instance()
  if not blockman or type(blockman.openChest) ~= "function" then
    return false, "Blockman.openChest is not a function"
  end
  local target = VectorUtil.newVector3i(best.x, best.y, best.z)
  local player = Game and Game:getPlayer()
  local ok, result = pcall(function()
    -- Common native shapes, from most likely to least:
    -- return blockman:openChest(target)
    -- return blockman:openChest(player, target)
    -- return blockman:openChest(player, best.x, best.y, best.z)
    return blockman:openChest(target)
  end)
  if not ok then return false, tostring(result) end
  return true, result
end

local function run()
  local best, position = nearest_chest()
  if not best then
    log("no chest found near the local player")
    return
  end
  log(string.format("nearest chest %d %d %d distance=%.2f", best.x, best.y, best.z, best.distance))
  log(string.format("player before %.2f %.2f %.2f", position.x, position.y, position.z))

  local moved, move_error = move_to(best)
  log("teleport local player: " .. tostring(moved) .. (move_error and (" (" .. move_error .. ")") or ""))

  if not ATTEMPT_OPEN then
    log("ATTEMPT_OPEN is false; stopping before the native call")
    return
  end

  local opened, open_error = open_chest(best)
  log("openChest: " .. tostring(opened) .. (open_error and (" (" .. tostring(open_error) .. ")") or ""))
end

if LuaTimer and type(LuaTimer.schedule) == "function" then
  LuaTimer:schedule(function()
    local ok, err = pcall(run)
    if not ok then log("experiment failed: " .. tostring(err)) end
  end, 5000)
else
  local ok, err = pcall(run)
  if not ok then log("experiment failed: " .. tostring(err)) end
end
