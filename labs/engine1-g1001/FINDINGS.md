# g1001 findings and test matrix

This file records what is known before the first live chest attempt. It is
deliberately separate from the probe README so a reader can see the evidence
and the unknowns without reading installation instructions.

## Source of truth

Decompiled tree:

```text
intensive-audit/engine1/g1001/out/source/lua/
```

Relevant files:

| File | Why it matters |
|---|---|
| `server/ScriptMain.lua` | registers `GameListener`, `ChestListener`, `PlayerListener`, `BlockListener` |
| `server/listener/GameListener.lua` | `GameInitEvent` prepares chest blocks |
| `engine_server/util/InventoryUtil.lua` | `prepareChest` turns configured positions into block id `54` |
| `server/listener/ChestListener.lua` | first-open clear/fill logic |
| `server/listener/PlayerListener.lua` | login, move, hurt, death and respawn gates |
| `server/Match.lua` | match status, `allowMove`, `allowPvp`, end conditions |
| `server/task/DisableMoveTask.lua` | waits `disableMoveTime`, then calls `prepareMatch` |
| `server/task/GamePrepareTask.lua` | waits `prepareTime`, then calls `startMatch` |
| `server/config/GameConfig.lua` | parses map config values |
| `engine_client/manager/PlayerManager.lua` | client player wrapper |
| `engine_client/packet/PidPacketSender.lua` | client `sendPacket` path |
| `engine_client/helper/GMHelper.lua` | shows the client GM surface and native getters |

## Chest lifecycle

`GameListener.onGameInit` runs after the server has a map config:

```lua
GameConfig:init(config)
GameServer:setInitPos(GameConfig.initPos[1])
EngineWorld:stopWorldTime()
InventoryUtil:prepareChest(GameConfig.inventory[1].pos)
RespawnConfig:prepareRespawnGoods()
```

`InventoryUtil:prepareChest` writes block id `54` at every configured chest
position:

```lua
for i, v in pairs(config) do
    local vc = VectorUtil.newVector3i(v.x, v.y, v.z)
    EngineWorld:setBlock(vc, 54)
end
```

The first time a player opens a chest position, the server-side event fires:

```lua
function ChestListener:onChestOpen(vec3, inv, rakssid)
    local sign = "x"..vec3.x.."y"..vec3.y.."z"..vec3.z
    if self.hasResetChest[sign] == nil then
        inv:clearChest()
        self:fillItem(inv)
        self.hasResetChest[sign] = true
    end
end
```

Key observations:

1. The handler checks **only** whether this chest position has been filled.
2. It does not check `GameMatch.curStatus`.
3. It does not check `GameMatch.allowMove`.
4. It does not check `GameMatch.allowPvp`.
5. It does not compare `rakssid` with the player’s current position.
6. The native chest-open path may still enforce proximity or block interaction;
   that code is not in the g1001 Lua.

The controller `inv` is the chest inventory supplied by the native event, not
the player inventory. Filling it does not by itself guarantee that the player
can take the items; the native container UI and server inventory sync still
apply.

## Movement and match timeline

Default `m1001_1` values:

| Setting | Seconds | Effect |
|---|---:|---|
| `waitingPlayerTime` | 150 | wait for players / start countdown |
| `disableMoveTime` | 20 | movement locked |
| `prepareTime` | 30 | movement enabled, PvP still off |
| `gameTime` | 480 | normal game |
| `ffStartTime` | 10 | transition to final fight |
| `ffTime` | 120 | final fight |
| `gameOverTime` | 30 | settlement/close |

`GameMatch.allowMove` starts `false`. `GameMatch:prepareMatch()` sets it to
`true` after `DisableMoveTask` ends. `PlayerListener.onPlayerMove` is:

```lua
function PlayerListener.onPlayerMove(player, x, y, z)
    return GameMatch.allowMove
end
```

So the first 20 seconds are the only period where normal movement is blocked by
g1001 Lua. After that, a player can move to a chest and open it during the
30-second prepare phase, before PvP is enabled. That is already a normal
“before the game” window; the interesting question is whether the client can
open a chest during the **first 20 seconds** or without being near it.

## Why an external probe first

The client native class surface is not fully annotated in the g1001 Lua. The
same game plugin contains the native class bindings, but the Lua tree only shows
the wrappers that the game itself uses. `openChest` appears in the native
member-name inventory, but the owning class and argument shape are not recorded
in the g1001 Lua.

Therefore the first client patch is a **read-only probe**:

- enumerate `Blockman.Instance()`, its `getPlayer()` result and
  `m_playerControl`
- scan around the local player for block id `54`
- log the exact position and distance
- log the names of matching methods, not call them

Only after that should a second script attempt a call. This avoids guessing a
native signature and potentially crashing the client.

## Test matrix

| # | Question | How | Expected data |
|---|---|---|---|
| T1 | Does the patched `data_report` load? | enter g1001, check `[bglx-e1] probe start` | plugin path, Lua version, client flag |
| T2 | Does the client expose `openChest`? | probe method dump | class + function present/absent |
| T3 | Is a chest near spawn? | probe chest scan | nearest coordinate/distance |
| T4 | Can the local player be moved before `allowMove`? | `chest_early.lua` with `ATTEMPT_OPEN=false` | local position changes, server response/log |
| T5 | Does `openChest` accept the probe’s shape? | set `ATTEMPT_OPEN=true` with one call shape | pcall result and any server inventory change |
| T6 | Does the server accept early interaction? | watch chest UI/items and server logs | accepted/rejected/no effect |
| T7 | Does it differ by chest distance? | nearest vs far chest | distance threshold if any |
| T8 | Does the server reject on `allowMove=false` independent of distance? | compare T4/T5 during first 20 s and after | state vs distance gate |

## What would count as a real finding

A useful result is not “the chest model opened on my screen.” It is one of:

- the server sent the chest contents to the client while the match was still in
  `DisableMove`; or
- the server accepted an interaction at a distance that the normal client cannot
  reach; or
- the client could take items before `GameMatch.allowMove` and they persisted
  into the active match.

A client-only animation or an empty container is not proof.

## What would not be a finding

- Opening a chest after movement is enabled. That is the intended gameplay.
- Seeing a chest block through the client wall. That is client rendering.
- Calling a native method that only changes the local UI.
- Sending a packet that the server ignores.
- A one-off desync with no inventory or match effect.

## Next source checks

Before the live attempt, confirm in the native/server side:

1. Where `CEvents.ChestOpenEvent` is raised and what arguments it receives.
2. Whether the server checks the player’s distance to `vec3` before raising it.
3. Whether the chest inventory is bound to the player or to the block position.
4. Whether `inv:clearChest()`/`fillItem` is server-side or a client prediction.
5. Whether `lua/server/listener/ChestListener.lua` is the only chest path or a
   native handler bypasses it.

Those checks determine whether a client-side early open can become a server
state change.
