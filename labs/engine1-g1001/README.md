# Engine 1 / g1001 lab

This is a separate lab under `labs/` for **Engine 1 game-plugin injection**, using g1001
(“Survival Games / hungry game”) as the first target. It is intentionally not
part of the engine2 BGLX runtime.

> **Live status (2026-12-04): the client-side appres injection did not run.**
> The patched `appres-g1001.zip` was installed and g1001 was entered. Logcat
> showed `CGame::loadScript pluginMainPath: .../g1001/lua/client/PluginMain.lua`,
> but neither the original `PluginMain` nor the probe produced a line. The
> original appres was restored. The current client appears to be native; the
> appres `res.pack` is the server-side script package, not a loaded client Lua
> entry. Do not treat `probe.lua` or `chest_early.lua` as active until a vector
> is confirmed. See [STATUS.md](STATUS.md). Engine 1 uses a different archive format
(`res.pack` + `sandboxol`), a different loader, and a different set of native
globals.

The immediate goal is to answer one question safely:

> Can a client-side g1001 script open a chest before the match starts, or before
> movement is enabled?

The second goal is developer ergonomics: one small injector, one external probe
file, clear logs, and no need to rebuild the whole package for every experiment.

## What is known about g1001

Source: the decompiled `g1001` v10113 tree in
`intensive-audit/engine1/g1001/out/source/lua/`.

- g1001 is a server-authoritative PvP / last-player-standing game.
- The match timeline is:
  `WaitingPlayer` → `DisableMove` → `Prepare` → `GameTime` → `FinalFight` →
  `GameOver`.
- `waitingPlayerTime` defaults to 150 seconds, `disableMoveTime` to 20,
  `prepareTime` to 30, and `gameTime` to 480 in `m1001_1`.
- `PlayerListener.onPlayerMove` returns `GameMatch.allowMove`. That is the only
  movement gate in the g1001 Lua.
- Chest blocks are placed by `InventoryUtil:prepareChest` when
  `CEvents.GameInitEvent` fires. `ChestListener:onChestOpen` then calls
  `inv:clearChest()` and fills the chest on its **first** open.
- `ChestListener:onChestOpen` does **not** check `GameMatch.curStatus`,
  `allowMove`, or the distance to the player. The server-side native chest-open
  path may still enforce proximity; that is the unknown to test.
- The player is teleported to an `initPos` on login, before movement is enabled.
- `clearChestWhenMove` is `false` in the default map.
- There is no shop or currency module in this game. The interesting early
  interaction is chest loot / inventory, not a wallet.

The important distinction:

- **Server Lua** owns rules such as movement, PvP, chest fill and match state.
- **Client Lua** can only call client-side native classes and send packets.
- A game-plugin patch changes the client. It does not change the server's copy
  of the game plugin.

So a client probe can try to reach or invoke a chest locally, but the server
still decides whether that chest interaction is accepted.

## Why the game plugin and not appres

Engine 1's plugin loader probes, in order:

1. map root `lua/plugins/<name>/<name>.lua`
2. game root `lua/plugins/<name>/<name>.lua`
3. Engine root `.../lua/plugins/<name>/<name>.lua`

The game root is the per-game `Media/Scripts/Game/<gid>/res.pack` that ships in
`plugin.zip`. `Plugins.LoadAllPlugins` always adds `data_report` (and
`new_vip`) to the plugin list, and `data_report` exists in the g1001 pack. That
makes `lua/plugins/data_report/data_report.lua` a reliable entry point.

This route avoids the shared appres `GameScriptHealthChecker` that blocked the
g1100 experiment. It still has the same high-level trust question: before
shipping this as a product, verify that the game's checksum/update path does not
replace or reject the patched game plugin.

## Files

```
engine1-g1001-lab/
  injector.py      patch g1001's data_report entry with a tiny external loader
  probe.lua        read-only client probe: globals, members, nearby chests
  install.py       copy the patched res.pack + sandboxol, with a backup
  README.md
```

The build uses `bgpack.PluginPack` from `build-battle`. It is the same editor
that round-trips engine1 `res.pack` and appends the matching KeyObject record to
`sandboxol`.

## Build the patched plugin

Run this from the lab directory with the Build Battle virtualenv:

```bash
../../../build-battle/.venv/bin/python injector.py \
  --plugin /path/to/g1001/plugin.zip \
  --out /tmp/g1001-plugin-probe.zip
```

The latest g1001 plugin can be downloaded from the game catalogue; the lab does
not commit a copy. The g1001 plugin is currently about 451 Lua entries and uses
two `sandboxol` frames.

`injector.py` does three things:

1. Opens the original `plugin.zip` with `PluginPack`.
2. Replaces the top of `lua/plugins/data_report/data_report.lua` with a small
   block that loads `probe.lua` from the app’s external files directory.
3. Saves a new zip with fresh `res.pack`, `sandboxol` and `checksums.md5`, then
   re-opens it and verifies every payload and KeyObject.

The original archive is never modified.

The loader is deliberately tiny. It only runs a file from the device:

```
/sdcard/Android/data/com.sandboxol.blockymods.channel.official/files/
  bglx/engine1/g1001/probe.lua
```

This is the fast loop: edit `probe.lua`, push it, restart the room, read the log.
No repack is needed for every probe change.

## Install on the device

The first time, enter g1001 once so the game creates its game folder. Then stop
the app and install the patched script files:

```bash
python3 install.py \
  --patched /tmp/g1001-plugin-probe.zip \
  --adb adb \
  --serial <device-serial>
```

The script:

- backs up the current `res.pack` and `sandboxol` as `.bglx-backup`
- copies the patched `res.pack` and `sandboxol` into
  `app_resources/Media/Scripts/Game/g1001/`
- pushes `probe.lua` to the external probe path
- never edits the map ZIP or the shared engine appres

The app-private folder needs root:

```text
/data/user/0/<package>/app_resources/Media/Scripts/Game/g1001/
```

The install script uses `adb shell su -c` on a rooted test device. Use
`--dry-run` to print the commands first.

## Run the first probe

Start logcat in one terminal:

```bash
adb logcat -c
adb logcat | grep -E 'bglx-e1|Lua|error'
```

Enter a g1001 room. This path is only active if the appres `PluginMain` vector
is actually executed. The live result in [STATUS.md](STATUS.md) is negative on
the tested build. The probe is also **not a panel**: it writes log lines only.

After the first run, you can replace the remote probe with the **experiment** script:

```bash
../../../build-battle/.venv/bin/python install.py \
  --patched /tmp/g1001-plugin-probe.zip \
  --probe chest_early.lua \
  --adb adb --serial <device-serial>
```

`chest_early.lua` starts with `ATTEMPT_OPEN = false`, so the first run only
finds a chest and moves the **local** player. Set it to `true` only after the
probe identifies the correct `openChest` shape.

The first probe is read-only. It logs:

- Lua and client state
- `Blockman.Instance()` and its matching members
- `EntityPlayer` methods matching `chest`, `open`, `position`, `use`
- `PlayerController` methods matching `chest`, `open`, `use`
- the local player position
- chest block id `54` within 24 blocks in x/z and ±8 in y
- the nearest chest coordinates and distances

The same lines are appended to:

```
/sdcard/Android/data/<package>/files/bglx-e1.log
```

The log path is attempted for both package ids.

## After the probe

Do not guess a native `openChest` signature. Use the probe output to establish:

1. Which object owns `openChest` (Blockman, EntityPlayer, PlayerController, or a
   class table).
2. Whether the client can set the local player’s position during the waiting
   phase.
3. Whether a chest is within native interaction range of the spawn.
4. Whether the server accepts a chest open while `allowMove` is false.

A second script can then try the smallest possible action:

- teleport to the nearest chest while still in `DisableMove`, or
- call the discovered `openChest` method with the exact receiver/arguments
  recorded by the probe, or
- send the client interaction through the native action path if one is exposed.

Every attempt should be wrapped in `pcall`, logged, and reversible. Do not run
it in a room with other players until the local-only path is proven.

## Current status

- The g1001 source analysis is static; no live chest attempt has been made.
- The game-plugin injector builds and verifies a patched archive.
- The probe is a diagnostic, not a cheat.
- The server-side proximity/state checks are not visible in the g1001 Lua and
  must be tested live.
- The exact `openChest` owner/arguments are unknown until the probe runs.

## Rollback

The install script writes backups next to the original files:

```text
res.pack.bglx-backup
sandboxol.bglx-backup
```

Restore them with root:

```bash
adb shell su -c \
  'cp -p /data/user/0/<package>/app_resources/Media/Scripts/Game/g1001/res.pack.bglx-backup \
        /data/user/0/<package>/app_resources/Media/Scripts/Game/g1001/res.pack'
```

Do the same for `sandboxol`, then restart the app.

## Safety notes

- This is a client-side experiment. It cannot change the platform game server.
- Do not upload a patched plugin to a public custom room or another user.
- Do not test on rooms with other players until the effect is understood.
- Keep the original plugin zip and a device backup.
- A client-side chest open may be rejected by the server, may be accepted, or
  may desync the client. Treat each outcome as data, not as a promise.
