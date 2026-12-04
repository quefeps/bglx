-- Exercise the g2021 surface against the shared engine2 host.
--   lua tests/test_g2021_surface.lua .

local root = arg[1] or "."
package.path = root .. "/bglx/runtime/?.lua;" .. package.path

local M = dofile(root .. "/tests/host_g2041.lua")
M.install({ strict = true })
rawset(_G, "Define", { TRAY_TYPE = { HAND_BAG = 1, BAG = 2, EXTRA_BAG = 3 } })
local X = require("client.bglx.init")
M.advance(250)

local file = assert(io.open(root .. "/premade/g2021/init.lua", "r"))
local source = file:read("*a")
file:close()
local loaded, err = bglx.script(source, "premade/g2021/init.lua")
local passed, failed = 0, 0
local function check(name, condition, detail)
  if condition then passed = passed + 1
  else failed = failed + 1; print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "")) end
end
check("surface compiled", loaded ~= nil, err)
local S = bglx.g2021
check("surface", type(S) == "table")
check("features", type(S.features) == "table" and #S.features >= 4)
check("actions", type(S.actions) == "table")

local function last()
  return M.sent[#M.sent]
end

S.actions.add_buff("myplugin/bgm_map001", 80)
check("add buff", last().pid == "addBuff" and last().buffCfg == "myplugin/bgm_map001" and last().time == 80)

S.actions.god(true)
check("god packet", last().pid == "addBuff" and last().buffCfg == "myplugin/bgm_map001")
S.actions.god(false)
S.actions.stop_loop("god")

S.actions.speed(true)
check("speed packet", last().pid == "addBuff" and last().buffCfg == "myplugin/move_block_speed")
S.actions.speed(false)
S.actions.stop_loop("speed")

S.actions.damage(true)
check("damage packet", last().pid == "addBuff" and last().buffCfg == "myplugin/damage")
S.actions.damage(false)
S.actions.stop_loop("damage")

S.actions.free_vip()
check("free vip", last().pid == "addBuff" and last().buffCfg == "myplugin/identity_svip")

S.actions.currency_test("gDiamonds", -100)
check("currency probe", last().pid == "OpenDeduction" and last().lottery.openCoinNum == -100)

-- One owned box, enough to exercise the zero-price open sequence.
local box_cfg = {
  name = "myplugin/treasure_pet_1",
  count = 1,
  lottery = { openCoinName = "gDiamonds", openCoinNum = 100, openCD = 0, openTime = 5 },
}
function Me:tray()
  return {
    query_trays = function()
      return {
        { tray = { query_items = function(_, filter)
          local item = {
            full_name = function() return box_cfg.name end,
            count = function() return box_cfg.count end,
            cfg = function() return box_cfg end,
          }
          return filter(item) and { item } or {}
        end } },
      }
    end,
  }
end
local boxes = S.actions.boxes()
check("owned boxes", #boxes == 1 and boxes[1].name == box_cfg.name, #boxes)
check("free box starts", S.actions.free_box(nil, 1) == true)
M.advance(7000)
local saw_show, saw_deduction, saw_open = false, false, false
for index = 1, #M.sent do
  local packet = M.sent[index]
  if packet.pid == "ShowTreasureBox" then saw_show = true end
  if packet.pid == "OpenDeduction" then saw_deduction = true end
  if packet.pid == "OpenTreasureBox" then saw_open = true end
end
check("free box show", saw_show)
check("free box zero price", saw_deduction)
check("free box grant", saw_open)

S.actions.stop_all()
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
