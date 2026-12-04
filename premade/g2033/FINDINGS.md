# g2033 attack surface notes

Scope: the shipped `g2033.zip` package from 2025-05-22 and the decompiled Lua in
this workspace. No live requests were sent while writing this. Each row was read
in the server source.

## Packet surface

| pid | fields | server behaviour | validation |
|---|---|---|---|
| `EntityValue` | `key`, `value`, optional `isBigInteger` | `self:setValue(key, value)` | none |
| `addBuff` | `buffCfg`, optional `time` | `self:addBuff(buffCfg, time)` | only the buff config lookup |
| `SetFly` | none | toggles `myplugin/fly_buff_test` | none |
| `setOnRun` | `status` | starts or stops the run training timer | none |
| `setOnHook` | `status` | starts or stops the hook training timer | none |
| `onPlayerJump` | none | adds agility for the packet | no rate gate in the handler |
| `triggerPortal` | `map`, `pos` | `self:setMapPos(map, pos)` | none |
| `ExchangeEquip` | `fullName` | creates the item if missing, then equips it | native item lookup |
| `doOpenBox` | `entityId`, `boxObjId` | opens the box through the production path | key balance is clamped to zero |
| `getRechargeAward` | `awardType`, `awardStatus` | pays a recharge reward row | condition is not compared to the real sum |
| `OnWatchAdResult` | `code`, `type`, `params` | grants a trial privilege or discount | no ad proof |
| `getKill` | `userIdList` | one DB read and one reply per id | no cap and no ownership check |

## Value keys that matter

`script_common/entity.lua` defines the storage. `EntityValue` has no whitelist,
so the key has to exist in `ValueDef` for the native setter to keep it.

| key | type | why it matters |
|---|---|---|
| `hurtSub` | number | `0` zeroes normal and absolute damage in `EntityServer:doAttack` |
| `curHp` | BigInteger | the heal path clamps on the way up, not on a direct write |
| `maxHp` | BigInteger | feeds the HP bar and heal cap |
| `atk` | BigInteger | direct attack value |
| `hp` | BigInteger | base HP value |
| `speed`, `agility` | BigInteger | stat values |
| `moveSpeed` | number | movement prediction and server movement |
| `bossHurt` | BigInteger | world boss damage |
| `rechargeSum` | number | read by recharge reward code |
| `rechargeAwardStatus` | number | stored status, not checked before reward |
| `levelGiftLv` | number | level gift price input |

Keys that are not in `ValueDef`, such as `gemRate` or `level`, are not guaranteed
to stick. Test those separately.

## Confirmed chains

### Permanent damage immunity

`addBuff` accepts `myplugin/buff_invincible` with no `time`. The buff has
`hurtSubPct: 1`, and the attribute handler does `hurtSub = hurtSub - 1`, which
lands on `0`. It also strips dizziness, frozen and grounded on application.
`EntityValue hurtSub=0` is the same end state without the buff. The buff version
lasts until death. There is no remove-buff packet in the package, so the surface
treats it as an action, not a reversible toggle.

### Free boxes

`handles:doOpenBox` needs only an entity id and a box object id. It marks the
open state before calling `GameProduction.gameProduct`. The production path then
subtracts the key cost and clamps a negative balance to zero instead of refusing
the open. The surface action is `open_box(box_obj_id)`.

### Recharge rewards

`rechargeAwardOperation` loads the reward rows and calls `onReceiveAward`
without comparing the row condition to `getRechargeSum()`. The shipped rows are
cosmetic and pet entitlements, and the code dedupes equipment, skin and pet
ownership. The surface calls both shipped types once.

### Trial privileges

`OnWatchAdResult` trusts `code=1`, `type=203301` and a `params` value from
`Define.BASE_PRIVILEGE`. The surface exposes `atkPlus`, `hpPlus`, `atkAttrPlus`,
`hpAttrPlus`, `agilityAttrPlus`, `speedAttrPlus` and `hookGoldPlus`. Each call
adds 300 seconds and is capped at `now + 86400`. Type `203302` is the attribute
upgrade discount, with `params` set to `Define.AttrType` 1 to 4.

### Teleport

`triggerPortal` calls `setMapPos(map, pos)`. If the map name is invalid, the
handler still applies the position to the current map. A valid map name moves
the player without the normal join path. The surface exposes the raw call.

### Player data lookup

`getKill` takes an unbounded list and pays one datastore read per id. The reply
contains `killNum`, `muscle`, `integral` and `advance` for the requested account.
The client handler emits `Event.EVENT_RANK_INFO_UPDATE`. The surface wraps the
request and a callback, with a timeout.

## Gated or dead

- `setting.json` has `openGM: false`.
- `C2SSPGMHandle` returns early when `World.openGM` is false.
- The `saveRegionInMap` and `removeRegionInMap` writers have no caller.
- `ExchangeEquip` depends on the native item lookup. It is not proven to create
  arbitrary assets.
- `SetFly` has no state field, so the server toggles the buff on every packet.

## Native boundaries

The package does not contain the native setter or the item lookup. Treat these
as the real limits:

- whether `setValue` accepts a key and value for every `ValueDef` entry
- whether `addItem` / `exchangeEquip` accepts an arbitrary full name
- whether movement and combat checks correct a client position or damage value

The surface only builds the packet. It does not claim those native calls accept
everything.
