-- g2021 Blocky Dungeons surface.
--
-- The pack has only three custom server handlers:
--   script_server/player_packet.lua: OpenDeduction, GameQuality, SendGameFPS
--
-- The treasure box handler trusts the lottery table from the client:
--   lottery.openCoinName / lottery.openCoinNum go straight to consumeDiamonds.
-- The real box price is item config. A zero openCoinNum reaches the same open
-- course as a paid box, and the reward roll is still server-side.
--
-- Buff names come from plugin/myplugin/buff. AddBuff is an engine packet, so
-- the buff helpers are intentionally explicit about what they send.

local function num(value)
  if value == nil then return 0 end
  if type(value) == "table" and value.IsBigInteger and BigInteger then
    local ok, back = pcall(BigInteger.Recover, value)
    if ok then value = back end
  end
  return tonumber(value) or 0
end

local function call(entity, method, ...)
  if entity == nil or type(entity[method]) ~= "function" then return nil end
  local ok, value = pcall(entity[method], entity, ...)
  return ok and value or nil
end

local function get(key)
  if Me == nil or type(Me.getValue) ~= "function" then return nil end
  local ok, value = pcall(Me.getValue, Me, key)
  return ok and value or nil
end

local S = {
  game = "g2021",
  state = {},
  timers = {},
  features = {},
  actions = {},
  experimental = {},
}

function S.actions.send(packet, resp)
  return bglx.send(packet, resp)
end

function S.actions.wallet()
  if Me == nil or type(Me.data) ~= "function" then return {} end
  local ok, data = pcall(Me.data, Me, "wallet")
  if not ok or type(data) ~= "table" then return {} end
  local out = {}
  for key, value in pairs(data) do
    if type(value) == "table" then out[key] = num(value.count)
    else out[key] = num(value) end
  end
  return out
end

function S.actions.info()
  if Me == nil then return nil end
  return {
    obj_id = Me.objID,
    name = Me.name,
    map = Me.map and Me.map.name or nil,
    pos = call(Me, "getPosition"),
    hp = num(call(Me, "getCurHp") or get("curHp")),
    max_hp = num(call(Me, "getMaxHp") or get("maxHp")),
    damage = num(call(Me, "getDamage") or get("damage")),
    move_speed = num(call(Me, "getMoveSpeed") or get("moveSpeed")),
    no_pvp = num(get("noPvp")),
    undamageable = num(get("undamageable")),
    unassailable = num(get("unassailable")),
  }
end

function S.actions.players()
  local out = {}
  local ok, list = pcall(function() return World.CurWorld:getAllEntity() end)
  if not ok or type(list) ~= "table" then return out end
  for _, entity in pairs(list) do
    local valid = true
    if type(entity.isValid) == "function" then
      local called, value = pcall(entity.isValid, entity)
      if called then valid = value ~= false end
    end
    if valid then
      out[#out + 1] = {
        obj_id = entity.objID,
        name = entity.name,
        is_player = entity.isPlayer and true or false,
        is_main = entity.isMainPlayer and true or false,
        hp = num(call(entity, "getCurHp")),
        max_hp = num(call(entity, "getMaxHp")),
        pos = call(entity, "getPosition"),
      }
    end
  end
  return out
end

function S.actions.loop(name, ms, fn)
  S.actions.stop_loop(name)
  if type(fn) ~= "function" then return nil end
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
end

--------------------------------------------------------------- buffs

function S.actions.add_buff(name, time)
  if type(name) ~= "string" then return false end
  bglx.send({ pid = "addBuff", buffCfg = name, time = time })
  return true
end

local function buff_loop(id, name, time)
  local function apply()
    S.actions.add_buff(name, time)
  end
  apply()
  S.actions.loop(id, math.max(500, (time or 4) * 200), apply)
end

-- bgm_map001 is the shipped map001 buff: noPvp, unassailable, undamageable.
-- It is reapplied every two seconds and each application lasts four seconds.
function S.actions.god(on)
  on = on and true or false
  if S.state.god == on then return end
  S.state.god = on
  if on then
    buff_loop("god", "myplugin/bgm_map001", 80)
  else
    S.actions.stop_loop("god")
  end
end

-- move_block_speed has moveSpeed 10 in its shipped setting.
function S.actions.speed(on)
  on = on and true or false
  if S.state.speed == on then return end
  S.state.speed = on
  if on then
    buff_loop("speed", "myplugin/move_block_speed", 80)
  else
    S.actions.stop_loop("speed")
  end
end

-- Client-local movement value. This is a prediction change, not a server
-- authority bypass. It is kept separate from the failed server buff probe.
function S.actions.local_speed(on)
  on = on and true or false
  if S.state.local_speed == on then return end
  if S.state.local_speed_original == nil then
    S.state.local_speed_original = num(get("moveSpeed"))
    if S.state.local_speed_original <= 0 then S.state.local_speed_original = 0.2 end
  end
  S.state.local_speed = on
  local value = on and 10 or S.state.local_speed_original
  if Me and type(Me.setValue) == "function" then
    pcall(Me.setValue, Me, "moveSpeed", value)
  end
  if Me and type(Me.setEntityProp) == "function" then
    pcall(Me.setEntityProp, Me, "moveSpeed", tostring(value))
  end
end

function S.actions.damage(on)
  on = on and true or false
  if S.state.damage == on then return end
  S.state.damage = on
  if on then
    buff_loop("damage", "myplugin/damage", 80)
  else
    S.actions.stop_loop("damage")
  end
end

function S.actions.free_vip()
  return S.actions.add_buff("myplugin/identity_svip")
end

--------------------------------------------------------------- treasure boxes

local function tray_types()
  local ok, define = pcall(function() return Define end)
  if not ok or define == nil or define.TRAY_TYPE == nil then return nil end
  return {
    define.TRAY_TYPE.HAND_BAG,
    define.TRAY_TYPE.BAG,
    define.TRAY_TYPE.EXTRA_BAG,
  }
end

function S.actions.boxes()
  local out = {}
  local kinds = tray_types()
  if not kinds or Me == nil or type(Me.tray) ~= "function" then return out end
  local ok, trays = pcall(function() return Me:tray():query_trays(kinds) end)
  if not ok or type(trays) ~= "table" then return out end
  for _, entry in pairs(trays) do
    local tray = entry.tray
    if tray and type(tray.query_items) == "function" then
      local items = tray:query_items(function(item)
        local cfg = item:cfg()
        return cfg and cfg.lottery ~= nil
      end)
      for _, item in pairs(items or {}) do
        local cfg = item:cfg()
        out[#out + 1] = {
          name = item:full_name(),
          count = num(item:count()),
          lottery = cfg.lottery,
        }
      end
    end
  end
  return out
end

function S.actions.free_box(box_name, count)
  local boxes = S.actions.boxes()
  local chosen
  for _, box in ipairs(boxes) do
    if box_name == nil or box.name == box_name or box.name:find(box_name, 1, true) then
      chosen = box
      break
    end
  end
  if not chosen then return false end
  count = math.max(1, math.min(tonumber(count) or 1, 20))
  local lottery = {}
  for key, value in pairs(chosen.lottery or {}) do lottery[key] = value end
  lottery.openCoinName = "gDiamonds"
  lottery.openCoinNum = 0
  local function one(index)
    bglx.send({ pid = "ShowTreasureBox", boxName = chosen.name })
    bglx.after(150, function()
      bglx.send({
        pid = "OpenDeduction",
        lottery = lottery,
        currOpencd = 0,
        treasurebox = {},
      })
      bglx.after(5400, function()
        bglx.send({ pid = "OpenTreasureBox", boxName = chosen.name })
        if index < count then bglx.after(500, function() one(index + 1) end) end
      end)
    end)
  end
  one(1)
  return true
end

function S.actions.free_all_boxes(count)
  local boxes = S.actions.boxes()
  local total = 0
  for _, box in ipairs(boxes) do
    if S.actions.free_box(box.name, count or 1) then total = total + 1 end
  end
  return total
end

-- Negative or zero price probe for the only custom payment handler. The
-- shipped handler accepts the value, but the native consumeDiamonds check is
-- the final gate. Do not put this on a default toggle.
function S.actions.currency_test(coin_name, amount)
  coin_name = coin_name or "gDiamonds"
  amount = tonumber(amount) or -100
  bglx.send({
    pid = "OpenDeduction",
    lottery = {
      openCoinName = coin_name,
      openCoinNum = amount,
    },
    currOpencd = 0,
    treasurebox = {},
  })
end

S.experimental.currency_test = S.actions.currency_test
S.experimental.god_buff = S.actions.god
S.experimental.speed_buff = S.actions.speed
S.experimental.damage_buff = S.actions.damage
S.experimental.free_vip = S.actions.free_vip
S.experimental.add_buff = S.actions.add_buff

S.capabilities = {
  free_box_price = {
    state = "static",
    transport = "OpenDeduction.openCoinNum = 0",
    requirement = "at least one owned lottery box",
    note = "server rolls rewards; native consumeDiamonds is the final gate",
  },
  god_mode = {
    state = "unsupported",
    note = "g2021 has no addBuff or EntityValue client handler; live AddBuff/addBuff/EntityValue probes did not change state",
  },
  speed = {
    state = "unsupported",
    note = "live client addClientBuff and Me:setValue probes did not change moveSpeed",
  },
  direct_currency = {
    state = "unsupported",
    note = "the only packet currency sink is consumeDiamonds via OpenDeduction; negative price probe did not change the wallet",
  },
}

--------------------------------------------------------------- feature table

local function toggle(id, label, default, apply, hint, risk)
  S.features[#S.features + 1] = {
    id = id, label = label, kind = "toggle", default = default and true or false,
    apply = apply, hint = hint, risk = risk,
  }
end

local function action(id, label, apply, hint, risk)
  S.features[#S.features + 1] = {
    id = id, label = label, kind = "action",
    apply = apply, hint = hint, risk = risk,
  }
end

action("free_box", "Free box open", function()
  S.actions.free_box(nil, 1)
end, "needs one owned treasure box; sets the deduction price to zero", "high")
action("free_boxes", "Open all boxes", function()
  S.actions.free_all_boxes(1)
end, "runs the zero-price open for every owned box", "high")
action("list_boxes", "List owned boxes", function()
  local boxes = S.actions.boxes()
  bglx.log("g2021 boxes=%d", #boxes)
  for _, box in ipairs(boxes) do bglx.log("  %s x%d", box.name, box.count) end
end, "writes the owned lottery items to the bglx log", "low")
action("wallet", "Show wallet", function()
  local wallet = S.actions.wallet()
  local keys = {}
  for key in pairs(wallet) do keys[#keys + 1] = key end
  table.sort(keys)
  bglx.log("g2021 wallet")
  for _, key in ipairs(keys) do bglx.log("  %s = %s", key, tostring(wallet[key])) end
end, "reads Me:data('wallet') on the client", "low")

bglx.g2021 = S
bglx.emit("g2021.surface", S)
return S
