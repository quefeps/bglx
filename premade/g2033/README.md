# g2033 Anime Fighting Simulator surface

This folder is a scripting surface, not a panel. `init.lua` builds
`bglx.g2033`, a table of actions and feature descriptions. A panel script can
turn that into rows, but the surface does not create any widgets.

```bash
bglx inject g2033.zip -o g2033-bglx.zip --script premade/g2033
```

If you do not want the generic bglx menu either, add `--no-menu`. The surface
still loads and your own panel can use it.

For iteration without rebuilding the zip, push the folder to the external
runner:

```bash
bglx push-scripts --game-id g2033 --script premade/g2033
```

Then open `bglx.open_executor()` from a key or script and press reload. External
scripts live in `map_temp/g2033/bglx/scripts/`.

## Build a panel on top

The shortest path uses the core helper:

```lua
bglx.register_features(bglx.g2033.features)
```

That registers every feature with `bglx.toggle` or `bglx.action`, so the default
panel draws the rows and the suggested keys become live. If you want a custom
layout, iterate the table yourself:

```lua
for _, feature in ipairs(bglx.g2033.features) do
  if feature.kind == "toggle" then
    bglx.toggle(feature.key, feature.label, feature.apply,
      { default = feature.default, id = feature.id })
  else
    bglx.action(feature.key, feature.label, feature.apply,
      { id = feature.id })
  end
end
```

Put either snippet in a separate script after `init.lua` loads, or write your
own layout with `bglx.ui`.

## Surface

| Field | Meaning |
|---|---|
| `bglx.g2033.features` | descriptors with `id`, `label`, `kind`, `key`, `default`, `apply`, `hint`, `risk` |
| `bglx.g2033.actions` | functions a panel can call directly |
| `bglx.g2033.state` | current toggle state and saved move speed |
| `bglx.g2033.timers` | active loop handles |

The default features are:

| id | kind | key | What it sends |
|---|---|---|---|
| `god` | toggle | `key.pull` | `EntityValue hurtSub` 0 or 1 |
| `fly` | toggle | `key.back` | `SetFly` and `Me:setFlyMode` |
| `train` | toggle | `key.top` | `setOnRun` and `setOnHook` |
| `agility` | toggle | `key.num` | `onPlayerJump` every second |
| `speed` | toggle | `key.sneak` | `EntityValue moveSpeed` 0.5 or saved |
| `invincible_buff` | action | none | `addBuff myplugin/buff_invincible` with no time |
| `claim_recharge` | action | none | `getRechargeAward` type 1 and 2 |
| `trial_privilege` | action | none | `OnWatchAdResult` type 203301, `atkPlus` |
| `lottery` | action | none | writes `lotteryTimes`, draws 10 |
| `giant` | action | none | `buff_rank_hero1`, 2x scale |
| `boss_rank` | action | none | writes `bossHurt` |
| `arena_rank` | action | none | writes `arenaScore` and `arenaMarchScore` |
| `damage` | action | none | writes `dmgPlu` and `dmgRealPlu` |
| `lifesteal` | action | none | writes `suckBlood` |
| `healing` | action | none | writes `healingPlu` |
| `vip_stats` | action | none | sets base privilege booleans |
| `defense_buff` | action | none | `player_skill_buff_defense` |
| `daily_gift_reset` | action | none | clears `buyDailyGiftTime` |
| `exercise_reset` | action | none | clears `exerciseTimes` |
| `activity_cooldown` | action | none | clears `activityKeyTime` |
| `monster_reward` | action | none | clears `monsterRewardStatus` |
| `gold_farm` | toggle | none | exchanges item 2450, then sells it every 1.6s |
| `free_packs` | action | none | `ExchangeEquip` for the five paid gcube pack sets |
| `free_gcube_shop` | action | none | free packs, VIP privileges and recharge cosmetics |
| `claim_all_recharge` | action | none | `getRechargeAward` types 1..6 with status -1 |
| `max_stats` | action | none | writes the BigInteger `atk`, `hp`, `curHp`, `maxHp`, `agility` and `speed` fields |
| `attack_nearest` | action | none | three `player_skill_11_1_hit` casts on the nearest player |
| `attack_all` | action | none | two melee casts on every other player |
| `kill_all` | action | none | 12 melee casts on every other player |

No keys are bound by this file. The `key` field is a suggestion for a panel.

The following experimental actions are direct table calls, not panel rows:

- `kill_aura` attacks the nearest player on a timer.
- `kill_all_safe` sends every other player to arena and attacks after a delay.
- `arena_kill` and `spawn_kill` are aliases for the pull-and-attack sequence.
- `send_to_arena`, `send_all_to_arena`, `send_to_gauntlet` and
  `send_all_to_gauntlet` use activity processes.

`MatchArena` / `ConfirmGauntlet` return early unless the matching process is
running. They are not a general teleport. Direct casts also deal zero damage to
a player with the safe-region invincible buff. Test both conditions before
calling these reliable.

## Direct actions

```lua
local a = bglx.g2033.actions

a.set_number("hurtSub", 0)
a.set_big("atk", 100000)
a.set_value("curHp", BigInteger.Create(1000000), true)
a.add_buff("myplugin/buff_invincible")
a.teleport({ x = 0, y = 80, z = 0 }, "map001")
a.open_box(box_obj_id)
a.exchange_equip("myplugin/equip_...")
a.claim_recharge(1, 0)
a.watch_ad_privilege("hpPlus")
a.watch_ad_intensify()
a.players()
a.info()
a.request_kills({ 123456 }, function(packet) end, 3000)
a.free_pack(2001)
a.free_all_packs()
a.free_gcube_shop()
a.attack_player(target_obj_id, 5)
a.send_to_arena(target_obj_id, true)
a.send_to_gauntlet(target_obj_id, 1)
a.spawn_kill(target_obj_id, 8)
a.free_gold(3)
a.kill_all(12)
a.kill_all_safe(12)
a.send_all_to_arena()
a.stop_all()
```

The full packet table and risk notes are in
[`SERVER-EXPLOITS.md`](SERVER-EXPLOITS.md). Some of the features are visible
grief actions, so `stop_all()` and a room you control are not optional.
`broadcast`, `private_message`, `refresh_box`, `rank_data` and `local_rank`
remain direct actions only.

`set_big` uses `BigInteger.Create` when the argument is a number. Pass an
existing BigInteger table if you already have one. `EntityValue` values for
`atk`, `hp`, `curHp`, `speed`, `agility` and `bossHurt` are BigInteger fields in
the shipped `ValueDef`. `hurtSub`, `moveSpeed`, `rechargeSum` and `levelGiftLv`
are plain numbers.

## Server behavior worth knowing

These are from the shipped g2033 decompile, not guesswork.

- `addBuff` accepts any configured buff and `time` may be omitted. The shipped
  `myplugin/buff_invincible` sets `hurtSubPct` 1, which subtracts 1 from
  `hurtSub`, so it reaches the same 0 as `EntityValue hurtSub=0` and is
  permanent until death.
- `SetFly` has no state field. The server toggles `myplugin/fly_buff_test` every
  time it receives the packet. `surface.actions.fly` tracks its own state so a
  panel refresh does not double-toggle.
- `setOnRun` and `setOnHook` take a `status` boolean and start server-side
  training timers.
- `onPlayerJump` pays agility on every packet with no rate gate in the handler.
  The surface loop is one packet per second, not a flood.
- `triggerPortal` takes a map name and a position. A bad map name still applies
  the position to the current map in the shipped handler.
- `doOpenBox` takes `entityId` and `boxObjId`. The shipped handler pre-sets the
  open state, then the key balance is clamped to zero instead of rejected.
- `getRechargeAward` takes `awardType` and `awardStatus`. The shipped handler
  does not compare the reward condition to the real recharge sum.
- `OnWatchAdResult` trusts `code`, `type` and `params`. Type 203301 is a trial
  privilege, type 203302 is the intensify discount.
- `getKill` accepts an unbounded `userIdList` and returns level and kill data for
  any id. The client event is `Event.EVENT_RANK_INFO_UPDATE`.
- `ExchangeEquip` creates the named equipment before equipping it in the shipped
  handler. The native item lookup is still the final gate. The five paid gcube
  packs are four equips each, so `free_all_packs()` creates 20 items without
  going through the PayShop checkout.
- `SyncPayShopOperation` still calls `player:consumeDiamonds`, which is a
  platform GCube payment. A client cannot make that endpoint free by changing a
  price or a positive currency field. The surface bypasses the pack contents
  through `ExchangeEquip` instead.
- `MatchArena` and `ConfirmGauntlet` look up `packet.objId` with no owner check.
  A target id moves that player into the activity and out of the safe region.
- `player_skill_11_1_hit` is a shipped MeleeAttack with a 5.4 multiplier. The
  server handler does not compare distance, so a target id is enough.
- Safe regions add `myplugin/buff_invincible`, which sets `hurtSub` to zero.
  Direct casts into that buff do no damage. `spawn_kill` pulls the target to
  arena first; it does not bypass the buff in place.
- `lotteryTimes` is a `ValueDef` number. `sendLotteryRequest` only checks that it
  is positive, so a client write reaches the normal draw path.
- The base privilege booleans (`atkPlus`, `hpPlus`, `atkAttrPlus`, `hpAttrPlus`,
  `agilityAttrPlus`, `speedAttrPlus`, `hookGoldPlus`) are `ValueDef` fields.
  `checkBasePrivilege` reads them before the trial timestamp.
- `bossHurt`, `arenaScore` and `arenaMarchScore` are writable and are read by the
  world boss and arena ranking paths.

## Risks

`EntityValue` writes are raw. A wrong key, a non-numeric value or a huge number
can break the client UI or get the account flagged. The server also recalculates
some stats from level and equipment, so a value may look changed on the client
and be ineffective in combat.

Use the smallest value that proves the point. Do not leave loops running when
you are done. `stop_all()` disables the toggles and cancels the loops.

The default panel can be dragged by its background. The `move` button cycles
through top center, left, right and both bottom corners so it can be moved away from
the movement pad.

No anti-cheat bypass is included here. This is a packet and value surface.
