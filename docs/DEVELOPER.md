# Developer guide

This is the shortest path from a Lua idea to something running in an engine2
game. For the code map, see [ARCHITECTURE.md](ARCHITECTURE.md); for naming and
formatting rules, see [STYLE.md](STYLE.md).

## 1. Install the tool

```bash
python3 -m pip install -e .
```

If the `bglx` script is not on `PATH`, use `python3 -m bglx`.

## 2. Write a script

```lua
bglx.ready(function()
  bglx.log("hello from %s", bglx.game)
end)

bglx.toggle("key.f6", "Test toggle", function(on)
  bglx.log("toggle %s", tostring(on))
end)

bglx.action("key.f7", "Test action", function()
  bglx.send({ pid = "SomePacket" })
end)
```

Scripts run after `World`, `Lib`, `World.CurWorld` and `Me.sendPacket` exist.
You do not need to guard the engine globals yourself unless you use them at load
time.

## 3. Install once

```bash
bglx install g2033.zip --game-id g2033 --script my-script.lua
```

`install` injects the zip, backs up the old one as `.bglx-backup` and pushes the
result over adb. Use `--dry-run` to see the commands first. If you prefer to do
the copy yourself, `inject` writes a local zip and prints the target path.

The first install is only the bootstrap. The runtime stays there.

## 4. Iterate without rebuilding

Put Lua files in:

```
.../map_temp/g2033/bglx/scripts/
```

Push them:

```bash
bglx push-scripts --game-id g2033 --script my-scripts/
```

In game, open the executor with `bglx.open_executor()` from a script or key, or
press `run` in the default panel. Press `reload all` after editing a file.

The runtime removes registrations from the previous external load before it
runs the new one. `bglx.toggle`, `bglx.action`, `bglx.key`, `bglx.on`,
`bglx.on_send` and `bglx.hook` handles made during that load are released
automatically.

If you need custom cleanup, register it:

```lua
bglx.on_unload(function()
  -- close a custom window, cancel a timer, restore a value
end)
```

## 5. Build a panel from a surface

A surface is data. `bglx.register_features` turns it into the normal panel rows:

```lua
local surface = bglx.g2033
if surface then
  bglx.register_features(surface.features)
end
```

That is enough for the default menu. If you want a different layout, iterate
`surface.features` and call `bglx.toggle` or `bglx.action` yourself. The surface
file must not create widgets.

## 6. Inspect a pack

```bash
bglx audit g2033.zip --game-id g2033 --inject-check
```

The output shows the loader archetype, entry format, Lua and BTS counts, modules
and whether the plugin layout injects and verifies. `bglx audit --all DIR` does
the corpus.

At runtime:

```lua
bglx.profile.title
bglx.profile.archetype
bglx.diagnostics()
bglx.log.recent(20)
```

## 7. Debug

Use `--verbose` in the packer to send the runtime log to `Lib.log` and `print`.
Without it, `bglx.log` only keeps an in-memory ring.

```bash
adb logcat | grep -E 'bglx|plugin\\.bglx'
```

The expected plugin line is:

```
load lua file success! plugin.bglx.lua.main
```

If the plugin line appears but the panel does not, the runtime loaded and the
GUI or touch layer is the next thing to check.

## 8. Package a game surface

Keep game-specific packet names, ids and assets in `premade/<game>/`. The core
must stay engine2-wide.

```text
premade/
  g2033/
    init.lua
    README.md
    FINDINGS.md
```

`init.lua` should build a table, not a panel. Add a README with the packet
shapes you verified. Add tests if the game has a real fixture.

## 9. Before calling a feature done

- it has a packet shape read from the decompiled server
- it does not rely on a client value the server ignores
- it restores state when it is a toggle
- it stops its timer in `stop_all` or `on_unload`
- it has a test or a clearly marked manual test
- the README says what is verified and what is not
