# Injection chain

This is the loader path bglx uses, with the engine source it was checked
against. The point is to be explicit about what is proven and what is assumed.

## Engine2 boot, as far as the Lua tree shows

Native code starts the client script tree. The relevant files are:

- `client/loader.lua`
- `client/main.lua`
- `common/preload.lua`
- `common/plugin_manager.lua`

`client/loader.lua` sets `World.isClient = true`, loads `common.preload` and the
GUI stack, then hands off to `client/main.lua`. The engine main requires the
framework and ends with:

```lua
Plugins.LoadAllPlugins()
Plugins.LoadPlugin("tween")
Plugins.LoadPlugin("new_vip")
if not IS_EDITOR then
  local pluginManager = require("common.plugin_manager")
  pluginManager:loadGamePlugins()
end
```

`common/plugin_manager.lua` is the important one:

```lua
function M:loadGamePlugins()
  local gamePath = Root.Instance():getGamePath():gsub("\\", "/")
  local pluginSearchPath = gamePath .. "?.lua"
  pluginLoaded = {}
  for pluginName, _ in Lib.dir("plugin", "directory") do
    loadPlugin(pluginName, pluginSearchPath)
  end
  _loadLua("lua/main", pluginSearchPath)
end
```

So the order is:

1. engine client main finishes its framework setup
2. every directory under `plugin/` gets `plugin/<name>/lua/main.lua` loaded
3. the game's own `lua/main.lua` is loaded

bglx uses step 2.

## Plugin environment

`loadPlugin` builds an environment with `__index = _G` and a require wrapper:

```lua
local env = setmetatable({}, { __index = _G })
local prefix = "plugin." .. pluginName .. ".lua."
function env.require(modName)
  local fullName = prefix .. modName
  ...
end
_loadLua(prefix .. "main", pluginSearchPath, env)
```

For bglx that means:

```
plugin/bglx/lua/main.lua
  requires client.bglx.init
  resolves to plugin.bglx.lua.client.bglx.init
  file is plugin/bglx/lua/client/bglx/init.lua
```

The plugin environment is not strict. `_G` is strict because
`common/preload.lua` installs a metatable that errors on undeclared global
reads and writes. `core.lua` creates the one global it needs with:

```lua
rawset(_G, "bglx", x)
```

Everything else stays local or lives in the `bglx` table. Scripts loaded by
the runtime should do the same.

## What the entry waits for

The plugin loads before the game's `lua/main.lua`, so `Me` may still be the
placeholder table and `World.CurWorld` may not be the real map yet. The core
does not use `Me` at load time. It schedules a timer and waits until:

- `World` and `Lib` are tables
- `World.CurWorld` is non-nil
- `Me` exists and `Me.sendPacket` is a function

At that point it loads the scripts from `client.bglx.scripts.index` and starts
the menu if it is enabled.

## BTS-only packs

Six packs in the corpus have no `lua/main.lua`. The engine client main still
runs, and `pluginManager:loadGamePlugins()` still runs. The game main load
prints a missing-file message and returns. The bglx plugin has already loaded.

That is why plugin mode is the default for the whole corpus and not only for
Lua-first games.

## Client mode

The older layout is:

```
lua/client/bglx/init.lua
```

CeriumCore demonstrated this slot on an engine2 map package. The 3.33.1 engine
tree does not show a generic `lua/client` directory scanner in the same way it
shows `plugin_manager`. The `--mode client` option exists for packs that are
known to load that slot. It is not the default.

## Why the entry files stay byte-identical

The packer only adds files under `plugin/bglx/` in plugin mode. It never reads
or rewrites `lua/main.lua` or `lua/script_client/main.lua`. That matters for
packs where those files are Lua 5.3 bytecode. It also means an entry hash check
sees the original bytes.

## Checksums and directory entries

The packer adds a correct `checksums.md5` line for every file it adds or
replaces. It also writes explicit directory entries for:

```
plugin/bglx/
plugin/bglx/lua/
plugin/bglx/lua/client/
plugin/bglx/lua/client/bglx/
plugin/bglx/lua/client/bglx/scripts/
```

Some VFS directory scanners infer parent directories from file paths. Some do
not. The explicit entries make `Lib.dir("plugin", "directory")` see `bglx` in
both cases.

## Runtime compatibility layer

The game-specific differences are kept in three places:

- `runtime/client/bglx/compat.lua`
  - readiness check
  - `Lib.subscribeKeyDownEvent`
  - `LuaTimer` / `World.Timer` / `World.LightTimer`
  - `Player.sendPacket`
- `runtime/client/bglx/ui.lua`
  - `Layout` / `Frame`
  - `StaticText` / `Text`
  - `Button` click bindings
- `runtime/client/bglx/profiles.lua`
  - generated metadata for the 31-pack corpus
  - no loader logic

The core does not branch on a game id. A new engine2 pack can load without a
profile. The profile is exposed as `bglx.profile` for diagnostics and for
scripts that want to know which loading model they are on.

## After injection

The zip install is the bootstrap. The runtime also scans the external folder
`<game>/bglx/scripts/` for `.lua` files after it becomes ready. This is the
executor path: the zip stays as it is while scripts are edited and reloaded.
`lfs` is used when present; otherwise `bglx/scripts/index.txt` provides the file
list. The file runner panel calls the same loader.

## Verification status

| Check | Result |
|---|---|
| 31 pack corpus audit | 31/31 engine2 |
| 31 pack plugin injection and `verify` | 31/31 pass |
| g2041 plugin boot on the host | pass |
| g2041 client layout boot on the host | pass |
| g2033 plugin boot on the host | pass |
| g2033 surface boot on the host | pass |
| real `common/plugin_manager.lua` loads the injected plugin | pass |
| live g2033 room boot, menu and executor | pass |
| live gameplay effect for each g2033 action | not checked |

The audit is structural. It proves the archive can take the plugin layout, the
directory entries are present, the entry files are unchanged and the checksums
match. It does not prove that every game's gameplay APIs behave the same at
runtime.

## Failure modes to check first

1. No `bglx` button and no panel.
   - confirm `plugin/bglx/lua/main.lua` is in the zip
   - confirm `common.plugin_manager.lua` exists in the engine build
   - check the engine log for `load lua file success! plugin.bglx.lua.main`
2. Plugin entry loads but `bglx` is nil.
   - the plugin require failed
   - check `[bglx]` in `Lib.log` or run with `--verbose`
3. `World`/`Lib` ready but no scripts.
   - check `client.bglx.scripts.index` in the zip
   - run `bglx verify`
4. Panel exists but clicks do nothing.
   - the build may not route CEGUI touches to root windows
   - use the key field on each feature as a fallback
5. `bglx.send` does nothing.
   - confirm `Me.sendPacket` exists
   - confirm `Player.sendPacket` is the client class method
