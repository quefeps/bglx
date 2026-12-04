-- g1001 engine1 client probe.
--
-- Loaded by the patched data_report plugin through the external loader. It is
-- read-only: it enumerates the client-side natives and scans nearby chest
-- blocks, but it does not move the player or call openChest. That makes the
-- first run safe to repeat in a live room.
--
-- Logs go to logcat and, when the app can write there, to:
--   /sdcard/Android/data/com.sandboxol.blockymods.channel.official/files/bglx-e1.log

local PREFIX = "[bglx-e1]"
local LOG_PATHS = {
  "/sdcard/Android/data/com.sandboxol.blockymods.channel.official/files/bglx-e1.log",
  "/storage/emulated/0/Android/data/com.sandboxol.blockymods.channel.official/files/bglx-e1.log",
  "/sdcard/Android/data/com.sandboxol.blockymods/files/bglx-e1.log",
}

local function write_log(line)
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

local function value_text(value)
  local kind = type(value)
  if kind == "function" then return "<function>" end
  if kind == "table" or kind == "userdata" then return "<" .. kind .. ">" end
  return tostring(value)
end

local function dump_members(label, object, pattern)
  local seen = {}
  local count = 0
  local function visit(source, depth)
    if source == nil or depth > 2 then return end
    local ok = pcall(function()
      for key, value in pairs(source) do
        local name = tostring(key)
        if not seen[name] and (pattern == nil or name:lower():find(pattern, 1, true)) then
          seen[name] = true
          count = count + 1
          write_log(string.format("%s.%s = %s", label, name, value_text(value)))
        end
      end
    end)
    if not ok then return end
  end

  local meta = getmetatable(object)
  if meta then
    visit(meta.__index, 1)
    visit(meta, 1)
  end
  visit(object, 1)
  write_log(string.format("%s: %d matching member(s)", label, count))
end

local function find_chests(radius)
  if not World or not Game or not VectorUtil then
    write_log("chest scan skipped: World/Game/VectorUtil missing")
    return
  end
  local player = Game:getPlayer()
  if not player then
    write_log("chest scan skipped: Game:getPlayer() is nil")
    return
  end
  local position = player:getPosition(0)
  if not position then
    write_log("chest scan skipped: player position is nil")
    return
  end
  local px, py, pz = math.floor(position.x), math.floor(position.y), math.floor(position.z)
  write_log(string.format("player position %.2f %.2f %.2f", position.x, position.y, position.z))

  local nearest = {}
  for x = px - radius, px + radius do
    for y = py - 8, py + 8 do
      for z = pz - radius, pz + radius do
        local block = World:getBlockId(VectorUtil.newVector3i(x, y, z))
        if block == 54 then
          local dx, dy, dz = x - position.x, y - position.y, z - position.z
          nearest[#nearest + 1] = { x = x, y = y, z = z, distance = math.sqrt(dx * dx + dy * dy + dz * dz) }
        end
      end
    end
  end
  table.sort(nearest, function(a, b) return a.distance < b.distance end)
  write_log(string.format("chest scan: %d chest block(s) within %d x/z blocks", #nearest, radius))
  for index = 1, math.min(#nearest, 12) do
    local hit = nearest[index]
    write_log(string.format("chest[%d] %d %d %d distance=%.2f", index, hit.x, hit.y, hit.z, hit.distance))
  end
end

local function probe()
  write_log("probe start")
  write_log("lua=" .. tostring(_VERSION) .. " isClient=" .. tostring(isClient) .. " game=" .. tostring(Game and Game.getGameId and Game:getGameId() or "?"))

  if Blockman and Blockman.Instance then
    local blockman = Blockman.Instance()
    write_log("Blockman.Instance() = " .. value_text(blockman))
    dump_members("Blockman", blockman, "chest")
    dump_members("Blockman", blockman, "open")
    dump_members("Blockman", blockman, "player")
    dump_members("Blockman", blockman, "control")

    local player = blockman:getPlayer()
    write_log("Blockman:getPlayer() = " .. value_text(player))
    if player then
      dump_members("EntityPlayer", player, "chest")
      dump_members("EntityPlayer", player, "open")
      dump_members("EntityPlayer", player, "position")
      dump_members("EntityPlayer", player, "use")
    end
    local control = blockman.m_playerControl
    if control then
      write_log("m_playerControl = " .. value_text(control))
      dump_members("PlayerController", control, "chest")
      dump_members("PlayerController", control, "open")
      dump_members("PlayerController", control, "use")
    end
  else
    write_log("Blockman global missing")
  end

  if PlayerManager and PlayerManager.getClientPlayer then
    local client = PlayerManager:getClientPlayer()
    write_log("PlayerManager:getClientPlayer() = " .. value_text(client))
    if client then
      write_log("client userId=" .. tostring(client.userId))
      if client.Player then
        dump_members("ClientPlayer.Player", client.Player, "chest")
        dump_members("ClientPlayer.Player", client.Player, "position")
      end
    end
  end

  find_chests(24)
  write_log("probe end")
end

if LuaTimer and type(LuaTimer.schedule) == "function" then
  LuaTimer:schedule(function()
    local ok, err = pcall(probe)
    if not ok then write_log("probe failed: " .. tostring(err)) end
  end, 4000)
else
  local ok, err = pcall(probe)
  if not ok then write_log("probe failed: " .. tostring(err)) end
end
