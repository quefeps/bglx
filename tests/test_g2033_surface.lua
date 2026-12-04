-- Exercise the g2033 surface against the g2041 host extended with the g2033
-- globals. Run from the repo root:
--   lua tests/test_g2033_surface.lua .

local root = arg[1] or "."
package.path = root .. "/bglx/runtime/?.lua;" .. package.path

local M = dofile(root .. "/tests/host_g2041.lua")
M.install({ strict = true })

local passed, failed = 0, 0
local function check(name, condition, detail)
  if condition then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

local X = require("client.bglx.init")
M.advance(250)

local file = assert(io.open(root .. "/premade/g2033/init.lua", "r"))
local source = file:read("*a")
file:close()

local loaded, err = bglx.script(source, "premade/g2033/init.lua")
check("surface compiled", loaded ~= nil, err)
local S = bglx.g2033
check("surface table", type(S) == "table")
check("surface is not global", rawget(_G, "g2033") == nil)
check("features", type(S.features) == "table" and #S.features >= 25)
check("actions", type(S.actions) == "table")

local by_id = {}
for _, feature in ipairs(S.features) do by_id[feature.id] = feature end
check("god feature", by_id.god and by_id.god.kind == "toggle")
check("invincible action", by_id.invincible_buff and by_id.invincible_buff.kind == "action")
check("surface has no panel before register", S.panel == nil)

local registered = X.register_features(S.features)
check("register_features", #registered >= 8)
check("register_features rows", #X.menu.rows() >= 8)

local function last_packet()
  return M.sent[#M.sent]
end

S.actions.set_number("hurtSub", 0)
check("set_number", last_packet().pid == "EntityValue" and last_packet().key == "hurtSub" and last_packet().value == 0)

S.actions.set_big("atk", 123)
check("set_big", last_packet().isBigInteger == true and last_packet().value.value == 123)

S.actions.fly(true)
check("fly packet", last_packet().pid == "SetFly")
check("fly local mode", M.fly_mode == 0.3)
S.actions.fly(false)
check("fly off mode", M.fly_mode == 0)

S.actions.auto_train(true)
check("train packets", M.sent[#M.sent].pid == "setOnHook" and M.sent[#M.sent - 1].pid == "setOnRun")
S.actions.auto_train(false)

S.actions.agility_loop(true)
local start = #M.sent
M.advance(2100)
local jumps = 0
for index = start + 1, #M.sent do
  if M.sent[index].pid == "onPlayerJump" then jumps = jumps + 1 end
end
check("agility loop", jumps >= 2, jumps)
S.actions.agility_loop(false)
local after_stop = #M.sent
M.advance(1200)
check("agility stopped", #M.sent == after_stop)

local players = S.actions.players()
check("players", #players == 2 and players[1].is_main == true)
local info = S.actions.info()
check("info", info and info.obj_id == 100 and info.hp == 100 and info.map == "map001")

S.actions.teleport({ x = 10, y = 20, z = 30 }, "map002")
check("teleport", last_packet().pid == "triggerPortal" and last_packet().map == "map002")

S.actions.open_box(55)
check("open box", last_packet().pid == "doOpenBox" and last_packet().boxObjId == 55 and last_packet().entityId == 100)

S.actions.exchange_equip("myplugin/equip_test")
check("exchange equip", last_packet().pid == "ExchangeEquip" and last_packet().fullName == "myplugin/equip_test")

S.actions.claim_recharge(1, 0)
check("recharge", last_packet().pid == "getRechargeAward" and last_packet().awardType == 1)

S.actions.watch_ad_privilege("hpPlus")
check("watch ad", last_packet().pid == "OnWatchAdResult" and last_packet().type == 203301 and last_packet().params == "hpPlus")

S.actions.watch_ad_intensify(2)
check("watch ad intensify", last_packet().pid == "OnWatchAdResult" and last_packet().type == 203302 and last_packet().params == 2)

local got = nil
S.actions.request_kills({ 123 }, function(packet) got = packet end, 2000)
check("getKill request", last_packet().pid == "getKill")
Lib.emitEvent(Event.EVENT_RANK_INFO_UPDATE, { userId = 123, advance = 7 })
check("getKill callback", got and got.userId == 123 and got.advance == 7)

S.actions.grant_privilege("atkPlus")
check("privilege", last_packet().pid == "EntityValue" and last_packet().key == "atkPlus" and last_packet().value == true)

S.actions.set_boss_hurt(9999)
check("boss hurt", last_packet().pid == "EntityValue" and last_packet().key == "bossHurt" and last_packet().isBigInteger == true)

S.actions.set_arena_score(500, 600)
check("arena score", last_packet().pid == "EntityValue" and last_packet().key == "arenaMarchScore")

S.actions.set_damage(500, 600)
check("damage", last_packet().pid == "EntityValue" and last_packet().key == "dmgRealPlu" and last_packet().value == 600)

S.actions.clear_activity_cooldown()
check("activity cooldown", last_packet().pid == "EntityValue" and last_packet().key == "activityKeyTime" and type(last_packet().value) == "table")

S.actions.reset_monster_reward()
check("monster reward", last_packet().pid == "EntityValue" and last_packet().key == "monsterRewardStatus")

S.actions.broadcast("hello")
check("broadcast", last_packet().pid == "ChatMessage" and last_packet().msg == "hello")

S.actions.exit_arena(200)
check("exit arena", last_packet().pid == "ExitArena" and last_packet().objId == 200)

S.actions.rank_data("mainRank", 1, 1, 5)
check("rank data", last_packet().pid == "GetRankFullData" and last_packet().len == 5)

local before_lottery = #M.sent
S.actions.lottery(2)
M.advance(600)
local draws = 0
for index = before_lottery + 1, #M.sent do
  if M.sent[index].pid == "sendLotteryRequest" then draws = draws + 1 end
end
check("lottery", draws >= 2, draws)
S.actions.stop_loop("lottery")

S.actions.god(true)
check("god on", last_packet().value == 0 and S.state.god == true)
S.actions.god(false)
check("god off", last_packet().value == 1 and S.state.god == false)

S.actions.stop_all()
check("stop all state", S.state.fly == false and S.state.train == false and S.state.agility == false)
check("stop all timers", next(S.timers) == nil)

local nearest = S.actions.nearest_player()
check("nearest player", nearest and nearest.obj_id == 200, nearest and nearest.obj_id)

local before_attacks = #M.sent
S.actions.attack_player(200, 2)
M.advance(400)
local attacks = 0
for index = before_attacks + 1, #M.sent do
  if M.sent[index].pid == "CastSkill" and M.sent[index].name == "myplugin/player_skill_11_1_hit" then
    attacks = attacks + 1
  end
end
check("attack player", attacks == 2, attacks)

S.actions.send_to_arena(200, true)
check("send to arena", last_packet().pid == "MatchArena" and last_packet().objId == 200 and last_packet().enterNow == true)
S.actions.send_all_to_arena()
check("send all to arena", last_packet().pid == "MatchArena" and last_packet().objId == 200)
S.actions.send_all_to_gauntlet(1)
check("send all to gauntlet", last_packet().pid == "ConfirmGauntlet" and last_packet().objId == 200)

local before_kill = #M.sent
S.actions.kill_all(2)
M.advance(400)
local kill_casts = 0
for index = before_kill + 1, #M.sent do
  if M.sent[index].pid == "CastSkill" and M.sent[index].targetID == 200 then kill_casts = kill_casts + 1 end
end
check("kill all packets", kill_casts == 2, kill_casts)

local before_safe = #M.sent
S.actions.kill_all_safe(1)
M.advance(2200)
local arena_pull = false
local safe_attack = false
for index = before_safe + 1, #M.sent do
  if M.sent[index].pid == "MatchArena" and M.sent[index].objId == 200 then arena_pull = true end
  if M.sent[index].pid == "CastSkill" and M.sent[index].targetID == 200 then safe_attack = true end
end
check("kill all safe pull", arena_pull and safe_attack)

S.actions.send_to_gauntlet(200, 1)
check("send to gauntlet", last_packet().pid == "ConfirmGauntlet" and last_packet().objId == 200)

S.actions.free_pack(2001)
local exchange_count = 0
for index = #M.sent - 3, #M.sent do
  if M.sent[index].pid == "ExchangeEquip" then exchange_count = exchange_count + 1 end
end
check("free pack", exchange_count == 4 and last_packet().fullName == "myplugin/equip_3401")

local before_packs = #M.sent
S.actions.free_all_packs()
check("free all packs", #M.sent - before_packs == 20)

local before_recharge = #M.sent
S.actions.claim_all_recharge()
check("claim all recharge", #M.sent - before_recharge == 6 and last_packet().awardStatus == -1)

local before_stats = #M.sent
S.actions.max_stats()
check("max stats", #M.sent - before_stats == 6 and last_packet().isBigInteger == true)

function Me:getEquip(kind) return { [1] = { itemId = 2450 } } end
local before_gold = #M.sent
S.actions.gold_farm(true)
M.advance(2500)
local sold = false
for index = before_gold + 1, #M.sent do
  if M.sent[index].pid == "sellEquip" and M.sent[index].type == 4 then sold = true end
end
S.actions.gold_farm(false)
check("gold farm", sold == true)

S.actions.kill_aura(true)
local before_aura = #M.sent
M.advance(500)
local aura_hits = 0
for index = before_aura + 1, #M.sent do
  if M.sent[index].pid == "CastSkill" then aura_hits = aura_hits + 1 end
end
S.actions.kill_aura(false)
check("kill aura", aura_hits >= 1, aura_hits)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
