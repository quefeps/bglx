# Injection vectors

bglx has one runtime and three ways to reach it. The vector is recorded as
`bglx.vector` and listed in `bglx.vectors`; the runtime code is the same in every
case.

| Vector | Entry | Loaded by | Use |
|---|---|---|---|
| `plugin` | `plugin/bglx/lua/main.lua` | `common/plugin_manager.lua` | Default for engine2 map packages |
| `client` | `lua/client/bglx/init.lua` | the map's client loader | Packs that do not scan `plugin/` |
| `external` | `<game>/bglx/scripts/*.lua` | `bglx.external.load_all` | Hot scripts after the zip is installed |

Plugin mode is the default because the engine's plugin manager runs before
`lua/main.lua`, including packages where that entry is Lua 5.3 bytecode. Client
mode is the older CeriumCore layout and remains an explicit fallback:
`bglx inject ... --mode client`.

External scripts are not a replacement for the runtime. They are loaded after
the embedded scripts and are removed before a reload. This is the fast path for
a UI or a game surface under development.

## Game-specific vectors

Game-specific code belongs in `premade/<game>/`, not in `core.lua`. A surface
can register feature rows with `bglx.register_features(surface.features)` or
build its own widgets with `bglx.ui`. The packer can ship it in the same archive:

```bash
bglx inject g2033.zip -o g2033-bglx.zip --script premade/g2033
```

An optional game script can also be pushed to the external folder:

```bash
bglx push-scripts --game-id g2033 --script premade/g2033
```

The runtime does not inspect the game id when it chooses a vector. Profiles in
`profiles.lua` describe UI and loader differences; they do not add game logic.
