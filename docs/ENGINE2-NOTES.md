# Engine2 notes for the next pass

This file is the map for the bits that change from game to game. The code that
is allowed to care is:

- `bglx/runtime/client/bglx/compat.lua`: readiness, keys, timers, packets, log
- `bglx/runtime/client/bglx/ui.lua`: widget type names and images

Everything else should stay engine-agnostic.

## Package shape

Engine2 games are plain ZIPs. Typical top level:

```
all_configs.lbc
asset/
resource/
plugin/myplugin/
setting.json
lua/main.lua
lua/script_client/
lua/script_server/
checksums.md5
```

`lua/main.lua` and other shipped modules may be:

- plain Lua source (some older packs), or
- Lua 5.3 bytecode, first bytes `1b 4c 75 61 53 00 19 93` (g2041, g2052, g2033).

bglx deliberately does not edit `lua/main.lua`. That is the main reason it can
support both without a decompile/recompile step.

`checksums.md5` is a list of `md5 *path` lines and usually covers only part of
the archive. bglx adds/replaces entries for its own files and leaves game
entries alone. The engine does not appear to enforce it at runtime, but keeping
it correct is cheap and avoids the obvious inconsistency.

## Injection paths

There are two layouts, and they are not equally well evidenced.

### plugin mode (default)

`client/main.lua` ends with:

```lua
local pluginManager = require("common.plugin_manager")
pluginManager:loadGamePlugins()
```

and `common/plugin_manager.lua` does:

```lua
for pluginName, _ in Lib.dir("plugin", "directory") do
  loadPlugin(pluginName, gamePath .. "?.lua")
end
_loadLua("lua/main", gamePath .. "?.lua")
```

`loadPlugin` loads `plugin/<name>/lua/main.lua` in an environment whose
`__index` is `_G` and whose `require` is prefixed with `plugin.<name>.lua.`.
The server calls the same function. That is why bglx's default layout is:

```
plugin/bglx/lua/main.lua
plugin/bglx/lua/client/bglx/init.lua
plugin/bglx/lua/client/bglx/core.lua
plugin/bglx/lua/client/bglx/scripts/<name>.lua
```

and why the entry starts with `if World ~= nil and World.isClient == false then
return nil end`.

The plugin environment is **not** strict, but `_G` is. New globals still need
`rawset(_G, ...)`; the runtime does that once for `bglx` and nothing else.

### client mode

CeriumCore ships `lua/client/ui/init.lua` inside an engine2 map and it runs
without a `require` from `lua/main.lua`. bglx supports the same slot:

```
lua/client/bglx/init.lua
lua/client/bglx/...
```

This is `--mode client`. The 3.33.1 engine Lua tree does not contain an obvious
generic `lua/client` scanner, so treat this mode as "works on packs that load
it" (CeriumCore is the live evidence). Plugin mode is the safe default.

### Strict `_G`

`common/preload.lua` ends with a metatable that errors on any undeclared global
read or write. `rawset(_G, "bglx", x)` is deliberate. Scripts loaded by bglx
should use locals, or `rawset` if they really need a global. The plugin entry
runs inside the plugin env, so its own locals are isolated.

### Entry files

Neither mode edits `lua/main.lua` or `lua/script_client/main.lua`. That is why
bytecode entry files are not a problem.

## Known build differences

| Area | g2041 Anime All Star | g2038 Trainers Arena | Fallback in bglx |
|---|---|---|---|
| Panel type | `Frame` | `Layout` | `ui.make({"Layout","Frame"})` |
| Text type | `Text` | `StaticText` | `ui.make({"StaticText","Text"})` |
| Button image | `set:new_gui_material.json image:player_list_bg` | `set:pokemonMain.json image:btn_9_greenbtn` | caller passes `opts.image`; default is engine skin |
| Click | `subscribe(UIEvent.EventButtonClick, fn)` | `registerEvent("ButtonClick", fn)` | `ui.on_click` binds both, debounced |
| Timer | `World.Timer(frames, fn)` / `LuaTimer` | same family | `compat.timer` prefers `LuaTimer`, then `World.Timer`, then `World.LightTimer`; all three return real cancels |
| Key | `Lib.subscribeKeyDownEvent(name, fn)` | same | `compat.on_key`, including the returned unbind function |
| Packet | `Player:sendPacket(pkt, resp)` | same | hooks `Player.sendPacket` (survives `Me` replacement), falls back to `Me` |
| Globals | strict `_G` metatable | same | `rawset(_G, "bglx", x)`; no other globals |

`World.Timer` units are frames at roughly 50 ms, not milliseconds. `g2041` uses
`World.Timer(20, fn)` as a one-second timer. `compat.timer` converts
milliseconds with `frames = ms / 50`.

`LuaTimer` is reached through `T(Lib, "LuaTimer")` and scheduled with
`timer:scheduleTimer(fn, ms, -1)` for repeating timers. Not every build exposes
it; the fallback path is tested.

## g2041 (Anime All Star), current test target

- Game id: `g2041`
- Test package: `BlockmanGO-App-Vault/engine2-g2041-gold/g2041-gold-full.zip`
- `lua/main.lua`: Lua 5.3 bytecode
- Engine in Waydroid: `libBlockManv2.so`, Android package
  `com.sandboxol.blockymods.channel.official`
- Important globals used by bglx: `World`, `Lib`, `Me`, `GUIWindowManager`,
  `GUISystem`, `UIEvent`, `T`
- Known UI assets: `set:new_gui_material.json image:player_list_bg`
- Known server handlers used by scripts: `onFreeGameSkill`, `SetFly`,
  `setOnRun`, `setOnHook`, `EntityValue` (see the g2041/g2033 notes in the
  workspace)

The headless host in `tests/host_g2041.lua` mirrors this API surface. It is not a
general fake engine; when g2041 changes, change the host with it.

## g2052 (Free City RP)

- `lua/main.lua` and `lua/script_client/main.lua` are bytecode.
- Client plugin modules are under `modules/*/client`; server under
  `modules/*/server`.
- `lua/client/*` is the bglx slot, not a game module.
- g2052's CEGUI touch routing did not deliver clicks to programmatic windows in
  the earlier packet and UI experiments in this workspace. If the panel is visible but dead, keep a keybind
  fallback; the runtime already gives every toggle/action a key when one is
  supplied.

## g2033 (Anime Fighting Simulator)

- 263/263 `lua/**/*.lua` files were Lua 5.3 bytecode.
- Entry point is `lua/main.lua`, which requires `script_common.*` then
  `script_client.main` or `script_server.main`.
- Server handlers trust `SetFly`, `setOnRun`, `setOnHook`, `onPlayerJump` and
  `EntityValue`; useful for scripts, not for the loader.

## g2038 (Trainers Arena)

- `Layout` / `StaticText` / `Button` widgets.
- Panel assets were `set:pokemonMain.json image:img_9_bgboard` and
  `btn_9_greenbtn`.
- `button:registerEvent("ButtonClick", fn)` is the working click binding.

## g2049 / g2066

- `hack.lua` loads as plain source in the plugin path even when the entry files
  are bytecode.
- g2049's programmatic panel received no touches; the auto loop was the
  workaround.
- g2066's panel was also not reliably touchable. Keybinds are the safe fallback.

## What to change for a new game

1. Run `bglx inject` on the package and confirm
   `plugin/bglx/lua/main.lua` and
   `plugin/bglx/lua/client/bglx/init.lua` appear, and `lua/main.lua` is
   unchanged.
2. Boot once. If the panel does not appear:
   - check `plugin/bglx/lua/main.lua` is actually in the zip and the game has a
     `plugin/` directory (the manager scans it);
   - check whether the game exposes `GUISystem.instance:GetRootWindow()`;
   - add the game's widget type names to `ui.make` calls.
3. If keys do nothing:
   - confirm `Lib.subscribeKeyDownEvent` exists;
   - check the game's key names (g2041 uses `key.num1`, `key.pull`, ...).
4. If `bglx.send` does nothing:
   - confirm the player global is `Me` and has `sendPacket`;
   - look at the game's decompiled `script_client/player/player_packet.lua`.
5. If a build needs a different base path or a different packet id field, change
   `compat.lua`, not every script.

## Not settled yet

- Whether every engine2 game auto-loads `lua/client/<name>/init.lua` or only the
  map packs that use the editor loader. Plugin mode avoids this question.
- Whether any build checks the whole archive hash rather than `checksums.md5`.
- Whether `Me` survives respawns as the same table. The packet hook now sits on
  `Player.sendPacket`, so a new `Me` should still inherit it; a live respawn
  test is still useful.
- The real g2041 in-game smoke test (panel render, key delivery, logcat).
