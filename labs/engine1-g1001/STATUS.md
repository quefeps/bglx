# g1001 live status — 2026-12-04

## What was tried

- Built `appres-g1001-probe.zip` by replacing
  `Media/Scripts/Game/g1001/lua/client/PluginMain.lua` in the v10114 appres
  pack with a Lua 5.3 bytecode loader.
- Installed it as
  `/data/user/0/com.sandboxol.blockymods.channel.official/app_resources/appres-g1001.zip`
  with a backup of the original.
- Pushed `probe.lua` to
  `/sdcard/Android/data/.../files/bglx/engine1/g1001/probe.lua`.
- Force-stopped the app and re-entered Survival Games.

## Result

The game loaded and joined a room. There was no in-game panel, which is
expected because the probe is a logger, not a menu. More importantly, logcat
showed only:

```text
[Lua]CGame::loadScript pluginMainPath:
  .../app_resources/Media/Scripts/Game/g1001/lua/client/PluginMain.lua
```

It did not show the original `plugin init222` line from `PluginMain.lua`, and
the probe never wrote `[bglx-e1]` to logcat or to `bglx-e1.log`.

The original `appres-g1001.zip` was restored after the test.

## Interpretation

The appres pack is downloaded and its `MediaZipFile` is replaced, but the
client does not appear to execute the game's `lua/client/PluginMain.lua`.
g1001's client UI and interaction are native. The appres `res.pack` is the
server-side game script package; the running room's server is remote.

The 1.3 MB public `plugin.zip` (451 entries) is not the same package as the
23-entry appres pack. It is the server/editor package, not a client overlay.

## What this rules out

- appres `PluginMain.lua` as a client-side injection vector, at least on this
  build
- a visible panel from `probe.lua` or `chest_early.lua` with the current patch
- changing the client’s chest interaction by editing appres Lua

## Next plausible vectors

1. **Native client hook** (Frida or equivalent) on the g1001 process. The
   native class index names `openChest` and `PlayerController`; the exact
   receiver/arguments still need tracing.
2. **Server-side custom room** where the game server uses a package or map that
   can be controlled. This is not the public-room path.
3. **Packet-level chest interaction** if the native client exposes a usable
   send path, with the server’s distance/state validation measured first.

Do not describe the appres patch as a working exploit. It is a researched
negative result.

## Files

- `appres_injector.py` — builder for the v10114 appres experiment.
- `install_appres.py` — installer/restore helper.
- `probe.lua` — read-only client logger, only useful if a vector executes it.
- `chest_early.lua` — conservative teleport experiment, `ATTEMPT_OPEN=false`.
- `FINDINGS.md` — server-side chest logic and test matrix.
