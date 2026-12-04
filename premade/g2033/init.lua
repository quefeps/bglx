-- g2033 Anime Fighting Simulator surface.
--
-- This file does not draw a panel. It exposes a table of actions and feature
-- descriptors that a panel can turn into rows. See README.md in this folder.
--
-- Verified against the shipped g2033 package and its decompiled server files:
--   script_server/player/player_packet.lua
--   script_server/player/player.lua
--   script_server/entity/entity.lua
--   script_common/entity.lua
--
-- Everything here is client-side. The server still validates what it wants.

local function num(value)
  if value == nil then return 0 end
  if type(value) == "table" and value.IsBigInteger and BigInteger then
    local ok, back = pcall(BigInteger.Recover, value)
    if ok then value = back end
  end
  return tonumber(value) or 0
end

local function big(value)
  if value == nil then return nil end
  if type(value) == "table" then return value end
  if not BigInteger then return value end
  local ok, result = pcall(BigInteger.Create, value)
  return ok and result or value
end

local function get(key)
  if Me == nil or type(Me.getValue) ~= "function" then return nil end
  local ok, value = pcall(Me.getValue, Me, key)
  return ok and value or nil
end

local function set_number(key, value)
  bglx.send({ pid = "EntityValue", key = key, value = value })
end

local function set_big(key, value)
  bglx.send({
    pid = "EntityValue",
    key = key,
    value = big(value),
    isBigInteger = true
  })
end

local function entity_info(entity)
  if entity == nil then return nil end
  local ok_valid = true
  if type(entity.isValid) == "function" then
    local called, valid = pcall(entity.isValid, entity)
    if called then ok_valid = valid ~= false end
  end
  if not ok_valid then return nil end

  local pos
  if type(entity.getPosition) == "function" then
    local called, value = pcall(entity.getPosition, entity)
    if called then pos = value end
  end

  local hp = nil
  if type(entity.getCurHp) == "function" then
    local called, value = pcall(entity.getCurHp, entity)
    if called then hp = num(value) end
  end

  local max_hp = nil
  if type(entity.getMaxHp) == "function" then
    local called, value = pcall(entity.getMaxHp, entity)
    if called then max_hp = num(value) end
  end

  local cfg
  if type(entity.getCfgName) == "function" then
    local called, value = pcall(entity.getCfgName, entity)
    if called then cfg = value end
  end

  return {
    obj_id = entity.objID,
    name = entity.name,
    is_player = entity.isPlayer and true or false,
    is_main = entity.isMainPlayer and true or false,
    cfg = cfg,
    hp = hp,
    max_hp = max_hp,
    pos = pos,
  }
end

local S = {
  game = "g2033",
  state = {},
  timers = {},
  features = {},
  actions = {},
}

--------------------------------------------------------------- raw packet API

function S.actions.send(packet, resp)
  return bglx.send(packet, resp)
end

function S.actions.set_number(key, value)
  set_number(key, value)
end

function S.actions.set_big(key, value)
  set_big(key, value)
end

function S.actions.set_value(key, value, is_big)
  if is_big or (type(value) == "table" and value.IsBigInteger) then
    set_big(key, value)
  else
    set_number(key, value)
  end
end

function S.actions.get_value(key)
  return get(key)
end

function S.actions.get_number(key)
  return num(get(key))
end

--------------------------------------------------------------- player state

local function call(entity, method)
  if entity == nil or type(entity[method]) ~= "function" then return nil end
  local ok, value = pcall(entity[method], entity)
  return ok and value or nil
end

function S.actions.info()
  if Me == nil then return nil end
  local hp = call(Me, "getCurHp")
  local max_hp = call(Me, "getMaxHp")
  local atk = call(Me, "getAtk")
  local speed = call(Me, "getSpeed")
  local move_speed = call(Me, "getMoveSpeed")
  local hurt_sub = call(Me, "getHurtSub")
  return {
    obj_id = Me.objID,
    name = Me.name,
    map = Me.map and Me.map.name or nil,
    pos = call(Me, "getPosition"),
    hp = num(hp ~= nil and hp or get("curHp")),
    max_hp = num(max_hp ~= nil and max_hp or get("maxHp")),
    atk = num(atk ~= nil and atk or get("atk")),
    speed = num(speed ~= nil and speed or get("speed")),
    move_speed = num(move_speed ~= nil and move_speed or get("moveSpeed")),
    hurt_sub = num(hurt_sub ~= nil and hurt_sub or get("hurtSub")),
  }
end

function S.actions.players()
  local out = {}
  local ok, list = pcall(function()
    return World.CurWorld:getAllEntity()
  end)
  if not ok or type(list) ~= "table" then return out end
  for _, entity in pairs(list) do
    local info = entity_info(entity)
    if info then out[#out + 1] = info end
  end
  return out
end

--------------------------------------------------------------- timers / loops

function S.actions.loop(name, ms, fn)
  if type(fn) ~= "function" then return nil end
  S.actions.stop_loop(name)
  local timer = bglx.every(ms, fn)
  S.timers[name] = timer
  return timer
end

function S.actions.stop_loop(name)
  local timer = S.timers[name]
  if timer then
    pcall(timer.cancel, timer)
    S.timers[name] = nil
  end
end

function S.actions.stop_all()
  for _, feature in ipairs(S.features) do
    if feature.kind == "toggle" and S.state[feature.id] then
      pcall(feature.apply, false)
    end
  end
  for name in pairs(S.timers) do
    S.actions.stop_loop(name)
  end
  return true
end

--------------------------------------------------------------- verified actions

function S.actions.add_buff(name, time)
  if type(name) ~= "string" then return false end
  bglx.send({
    pid = "addBuff",
    buffCfg = name,
    time = time,
  })
  return true
end

-- Lottery times is a ValueDef field. The server checks it before a draw, so a
-- client write of lotteryTimes makes the draw path usable without a recharge.
function S.actions.lottery(count)
  count = math.max(1, tonumber(count) or 1)
  local current = num(get("lotteryTimes"))
  if current < count then set_number("lotteryTimes", count) end
  local sent = 0
  S.actions.loop("lottery", 200, function()
    bglx.send({ pid = "sendLotteryRequest" })
    sent = sent + 1
    if sent >= count then S.actions.stop_loop("lottery") end
  end)
end

function S.actions.set_boss_hurt(value)
  set_big("bossHurt", value or 1000000000)
end

-- dmgPlu and dmgRealPlu are multipliers in EntityServer:getDamageProps. The
-- shipped server reads both when it builds attack props.
function S.actions.set_damage(value, real)
  value = tonumber(value) or 1000
  real = tonumber(real) or value
  set_number("dmgPlu", value)
  set_number("dmgRealPlu", real)
end

function S.actions.set_lifesteal(value)
  set_number("suckBlood", tonumber(value) or 1)
end

function S.actions.set_healing(value)
  set_number("healingPlu", tonumber(value) or 100)
end

function S.actions.set_arena_score(value, march)
  set_number("arenaScore", value or 1000000)
  if march then set_number("arenaMarchScore", march) end
end

function S.actions.reset_daily_gift()
  set_number("buyDailyGiftTime", 0)
end

function S.actions.reset_exercise()
  set_number("exerciseTimes", 0)
end

-- Arena, exercise and world boss check activityKeyTime.startTime. An empty
-- table has no startTime, so the cooldown check falls through.
function S.actions.clear_activity_cooldown()
  bglx.send({ pid = "EntityValue", key = "activityKeyTime", value = {} })
end

function S.actions.reset_monster_reward()
  S.actions.set_value("monsterRewardStatus", false, false)
end

function S.actions.broadcast(msg)
  if type(msg) ~= "string" then return false end
  bglx.send({ pid = "ChatMessage", msg = msg })
  return true
end

function S.actions.private_message(target_id, target_name, msg)
  if type(msg) ~= "string" then return false end
  bglx.send({
    pid = "ChatMessageToPrivate",
    targetId = target_id,
    targetName = target_name,
    msg = msg,
  })
  return true
end

function S.actions.match_arena(obj_id, enter_now)
  bglx.send({
    pid = "MatchArena",
    objId = obj_id or (Me and Me.objID),
    enterNow = enter_now and true or false,
  })
end

function S.actions.exit_arena(obj_id)
  bglx.send({
    pid = "ExitArena",
    objId = obj_id or (Me and Me.objID),
  })
end

function S.actions.confirm_gauntlet(activity_type, obj_id)
  bglx.send({
    pid = "ConfirmGauntlet",
    type = activity_type,
    objId = obj_id or (Me and Me.objID),
  })
end

function S.actions.refresh_box(player_id, box_id)
  bglx.send({
    pid = "requestRefreshBoxState",
    playerId = player_id,
    boxId = box_id,
  })
end

function S.actions.rank_data(rank_type, sub_id, start, len)
  bglx.send({
    pid = "GetRankFullData",
    rankType = rank_type,
    subId = sub_id,
    start = start or 1,
    len = len or 10,
  })
end

function S.actions.local_rank(rank_type)
  bglx.send({ pid = "requestLocalRankData", rankType = rank_type or "mainRank" })
end

-- The server handler toggles the fly buff. The packet has no state field; the
-- client GM sends the same packet. Keep the local state in sync so a panel does
-- not double-toggle by accident.
function S.actions.fly(on)
  on = on and true or false
  if S.state.fly == on then return end
  S.state.fly = on
  bglx.send({ pid = "SetFly" })
  if Me and type(Me.setFlyMode) == "function" then
    pcall(Me.setFlyMode, Me, on and 0.3 or 0)
  end
end

function S.actions.auto_train(on)
  on = on and true or false
  if S.state.train == on then return end
  S.state.train = on
  bglx.send({ pid = "setOnRun", status = on })
  bglx.send({ pid = "setOnHook", status = on })
end

function S.actions.agility_loop(on)
  on = on and true or false
  if S.state.agility == on then return end
  S.state.agility = on
  if not on then
    S.actions.stop_loop("agility")
    return
  end
  S.actions.loop("agility", 1000, function()
    bglx.send({ pid = "onPlayerJump" })
  end)
end

function S.actions.god(on)
  on = on and true or false
  if S.state.god == on then return end
  S.state.god = on
  -- hurtSub is a normal number in ValueDef. 0 zeroes normal and absolute
  -- damage in the shipped server formula.
  set_number("hurtSub", on and 0 or 1)
end

function S.actions.move_speed(on)
  on = on and true or false
  if S.state.move_speed == on then return end
  if S.state.move_speed_original == nil then
    S.state.move_speed_original = num(get("moveSpeed"))
    if S.state.move_speed_original <= 0 then S.state.move_speed_original = 0.2 end
  end
  S.state.move_speed = on
  local value = on and 0.5 or S.state.move_speed_original
  set_number("moveSpeed", value)
  if Me and type(Me.setEntityProp) == "function" then
    pcall(Me.setEntityProp, Me, "moveSpeed", tostring(value))
  end
end

-- Permanent until death, because the server accepts a buff with no time.
function S.actions.invincible_buff()
  S.state.invincible_buff = true
  return S.actions.add_buff("myplugin/buff_invincible")
end

function S.actions.claim_recharge(award_type, status)
  award_type = award_type or 1
  status = status or 0
  bglx.send({
    pid = "getRechargeAward",
    awardType = award_type,
    awardStatus = status,
  })
end

function S.actions.watch_ad_privilege(privilege)
  privilege = privilege or "atkPlus"
  bglx.send({
    pid = "OnWatchAdResult",
    code = 1,
    type = 203301,
    params = privilege,
  })
end

function S.actions.watch_ad_intensify(attr_type)
  -- Define.AttrType is 1=atk, 2=hp, 3=agility, 4=speed. The server appends the
  -- value to "attrUpDiscountFlag", so a boolean here would be the wrong shape.
  bglx.send({
    pid = "OnWatchAdResult",
    code = 1,
    type = 203302,
    params = attr_type or 1,
  })
end

function S.actions.teleport(pos, map)
  if type(pos) ~= "table" then return false end
  bglx.send({
    pid = "triggerPortal",
    map = map or (Me and Me.map and Me.map.name),
    pos = pos,
  })
  return true
end

function S.actions.open_box(box_obj_id, entity_id)
  if box_obj_id == nil then return false end
  bglx.send({
    pid = "doOpenBox",
    boxObjId = box_obj_id,
    entityId = entity_id or (Me and Me.objID),
  })
  return true
end

function S.actions.exchange_equip(full_name)
  if type(full_name) ~= "string" then return false end
  bglx.send({ pid = "ExchangeEquip", fullName = full_name })
  return true
end

-- getKill has no request id. The client handler emits
-- Event.EVENT_RANK_INFO_UPDATE for every row the server returns.
function S.actions.request_kills(user_ids, on_result, timeout_ms)
  if type(user_ids) ~= "table" or type(on_result) ~= "function" then return nil end
  local stop
  local done = false
  local function finish()
    if done then return end
    done = true
    if stop then pcall(stop) end
  end
  local ok, unbind = pcall(function()
    return Lib.subscribeEvent(Event.EVENT_RANK_INFO_UPDATE, function(packet)
      if done then return end
      pcall(on_result, packet)
    end)
  end)
  if ok and unbind then stop = unbind end
  bglx.send({ pid = "getKill", userIdList = user_ids })
  if timeout_ms ~= 0 then
    bglx.after(timeout_ms or 3000, finish)
  end
  return finish
end

S.privileges = {
  { key = "atkPlus", label = "ATK privilege" },
  { key = "hpPlus", label = "HP privilege" },
  { key = "atkAttrPlus", label = "ATK attr privilege" },
  { key = "hpAttrPlus", label = "HP attr privilege" },
  { key = "agilityAttrPlus", label = "Agility attr privilege" },
  { key = "speedAttrPlus", label = "Speed attr privilege" },
  { key = "hookGoldPlus", label = "Training gold privilege" },
}

-- checkBasePrivilege reads the base key first, then the tryOut timestamp. Either
-- write grants the privilege because the key is in ValueDef. The base boolean
-- is permanent; the tryOut key is time limited.
function S.actions.grant_privilege(key, seconds)
  if type(key) ~= "string" then return false end
  if seconds and seconds > 0 and Define and Define.TRY_OUT_PRIVILEGE then
    local try_key = Define.TRY_OUT_PRIVILEGE[key]
    if try_key then
      set_number(try_key, os.time() + seconds)
      return true
    end
  end
  S.actions.set_value(key, true, false)
  return true
end

function S.actions.revoke_privilege(key)
  if type(key) ~= "string" then return false end
  S.actions.set_value(key, false, false)
  local try_key = Define and Define.TRY_OUT_PRIVILEGE and Define.TRY_OUT_PRIVILEGE[key]
  if try_key then set_number(try_key, 0) end
  return true
end

function S.actions.grant_all_privileges()
  for _, privilege in ipairs(S.privileges) do
    S.actions.grant_privilege(privilege.key)
  end
end

-- Notable shipped buffs. The server accepts any configured buff name through
-- addBuff; these are the ones with effects a player can see.
S.buffs = {
  { name = "myplugin/buff_invincible", label = "Invincible", effect = "hurtSubPct 1", risk = "high" },
  { name = "myplugin/buff_invincible_no_effect", label = "Invincible (no effect)", effect = "hurtSubPct 1", risk = "high" },
  { name = "myplugin/buff_rank_hero1", label = "2x size", effect = "scale 2", risk = "high" },
  { name = "myplugin/buff_rank_hero2", label = "1.5x size", effect = "scale 1.5", risk = "medium" },
  { name = "myplugin/fly_buff_test", label = "Fly", effect = "fly modulus 0.17", risk = "medium" },
  { name = "myplugin/player_skill_buff_defense", label = "Defense 30%", effect = "hurtSubPct 0.3", risk = "medium" },
  { name = "myplugin/buff_jump1", label = "Jump 1", effect = "jump and gravity override", risk = "medium" },
  { name = "myplugin/buff_jump2", label = "Jump 2", effect = "jump and gravity override", risk = "medium" },
  { name = "myplugin/buff_jump3", label = "Jump 3", effect = "jump and gravity override", risk = "medium" },
}

--------------------------------------------------------------- feature table

local function toggle(id, label, key, default, apply, hint, risk)
  S.features[#S.features + 1] = {
    id = id,
    label = label,
    kind = "toggle",
    key = key,
    default = default and true or false,
    apply = apply,
    hint = hint,
    risk = risk,
  }
end

local function action(id, label, key, apply, hint, risk)
  S.features[#S.features + 1] = {
    id = id,
    label = label,
    kind = "action",
    key = key,
    apply = apply,
    hint = hint,
    risk = risk,
  }
end

toggle("god", "Invincible (hurtSub)", "key.pull", false, S.actions.god,
  "sets hurtSub 0 on, 1 off", "high")
toggle("fly", "Fly", "key.back", false, S.actions.fly,
  "server fly buff plus local fly mode", "medium")
toggle("train", "Auto train", "key.top", false, S.actions.auto_train,
  "setOnRun and setOnHook server timers", "low")
toggle("agility", "Agility loop", "key.num", false, S.actions.agility_loop,
  "onPlayerJump every second", "medium")
toggle("speed", "Move speed", "key.sneak", false, S.actions.move_speed,
  "moveSpeed 0.5, restores the old value", "medium")
action("invincible_buff", "Invincible buff", nil, S.actions.invincible_buff,
  "addBuff with no time, lasts until death", "high")
action("claim_recharge", "Claim recharge rewards", nil, function()
  S.actions.claim_recharge(1, 0)
  S.actions.claim_recharge(2, 0)
end, "first recharge and super first recharge rows", "medium")
action("trial_privilege", "Trial atk privilege", nil, function()
  S.actions.watch_ad_privilege("atkPlus")
end, "OnWatchAdResult type 203301, atkPlus", "medium")
action("lottery", "Lottery x10", nil, function()
  S.actions.lottery(10)
end, "writes lotteryTimes and draws 10", "high")
action("giant", "2x size buff", nil, function()
  S.actions.add_buff("myplugin/buff_rank_hero1")
end, "permanent buff until removed or death", "high")
action("boss_rank", "World boss damage", nil, function()
  S.actions.set_boss_hurt(1000000000)
end, "sets the bossHurt value used by the world boss ranking", "high")
action("damage", "Damage x1000", nil, function()
  S.actions.set_damage(1000, 1000)
end, "sets the dmgPlu and dmgRealPlu multipliers", "high")
action("lifesteal", "Lifesteal", nil, function()
  S.actions.set_lifesteal(1)
end, "sets suckBlood", "medium")
action("healing", "Healing x100", nil, function()
  S.actions.set_healing(100)
end, "sets healingPlu", "medium")
action("arena_rank", "Arena score", nil, function()
  S.actions.set_arena_score(1000000, 1000000)
end, "sets arenaScore and arenaMarchScore", "high")
action("daily_gift_reset", "Reset daily gift timer", nil, S.actions.reset_daily_gift,
  "allows another purchase today, still costs diamonds", "medium")
action("exercise_reset", "Reset exercise count", nil, S.actions.reset_exercise,
  "sets exerciseTimes to 0", "medium")
action("activity_cooldown", "Clear activity cooldown", nil, S.actions.clear_activity_cooldown,
  "clears activityKeyTime for arena, exercise and world boss", "high")
action("monster_reward", "Reset monster reward flag", nil, S.actions.reset_monster_reward,
  "allows another activity item pickup", "medium")
action("vip_stats", "VIP stat privileges", nil, S.actions.grant_all_privileges,
  "sets the base ValueDef privilege booleans", "high")
action("defense_buff", "Defense 30%", nil, function()
  S.actions.add_buff("myplugin/player_skill_buff_defense")
end, "addBuff player_skill_buff_defense", "medium")

-- Expose the surface. No panel is created here.
bglx.g2033 = S

-- A script that loads after this one can use bglx.g2033. A script that waits
-- for ready can also bind this event.
bglx.emit("g2033.surface", S)

return S
