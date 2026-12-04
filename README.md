<h1 align="center">BGLX</h1>

<p align="center">
  <a href="https://discord.gg/KWumB8hkBp">
    <img alt="Discord invite" src="https://img.shields.io/badge/Discord-Join%20the%20community-5865F2?style=for-the-badge&logo=discord&logoColor=white">
  </a>
</p>

<p align="center">
  by <a href="https://github.com/quefeps"><strong>quefep</strong></a>
</p>

---

**Blockman GO Lua eXecutor** — a small, practical toolkit for running your own
Lua scripts inside supported Blockman GO **engine2** game packages.

BGLX is not a cheat pack with a list of built-in features. It is the layer that
lets *you* build the features, panels and tools you want, without editing the
game's own Lua files.

> Unofficial project. Not affiliated with Sandboxol or Blockman GO. Use it at
> your own risk.

## What BGLX does

BGLX has two parts:

- **A packer** — takes a copy of a game archive and adds the BGLX runtime to it.
  It updates the archive's checksums so the game sees a consistent package.
- **A Lua runtime** — starts before the game's own scripts and gives your
  scripts a simple `bglx` API for keys, timers, events, hooks, packets and a
  small on-screen panel.

Once BGLX is running, a script can create a panel, bind a key, run something on
a timer, watch outgoing packets, or hook a game method. The core is
game-independent. Anything specific to one game belongs in `premade/<game>/`.

BGLX targets **engine2** map packages. It is not an engine1 tool and it does
not use native or kernel hooks.

## How it works

The short version:

1. You give the packer a game zip and a Lua script or folder.
2. BGLX copies the zip, adds the runtime under `plugin/bglx/`, and refreshes the
   file checksums.
3. The game's plugin loader starts BGLX before the game's normal main script.
4. BGLX waits until the game is ready, then loads your scripts and builds the
   panel.
5. You install the new zip on the device and open the panel in the game.

```
game.zip
   │
   ├─ bglx inject ──► game-bglx.zip
   │                    ├─ plugin/bglx/lua/main.lua
   │                    ├─ plugin/bglx/lua/client/bglx/...
   │                    └─ updated checksums
   │
   └─ game loads BGLX ──► bglx runtime ──► your scripts ──► panel / keys / packets
```

The original archive is never edited in place. Keep a backup of it, and keep
the output archive separate.

Plugin mode is the default because engine2's plugin loader runs before the
game's own `lua/main.lua`. Some packages use a different client layout; for
those, `--mode client` writes the older `lua/client/bglx/init.lua` layout.
Neither mode edits the game's main script.

For the full loader chain and the exact engine files involved, see
[docs/INJECTION.md](docs/INJECTION.md).

## What you can use it for

- Build a custom in-game panel for a game or server.
- Bind keys to tools, tests or quality-of-life actions.
- Run code on a timer or on a named event.
- Watch or tap outgoing packets while debugging.
- Hook a game method to see what it receives and returns.
- Keep one shared core and put game-specific features in `premade/`.
- Iterate quickly with external scripts, without rebuilding the zip each time.
- Learn how engine2's Lua side is put together.

BGLX does **not** include built-in gameplay cheats, and it does not promise that
a modified archive will pass every anti-cheat or integrity check. What you build
with it is your responsibility.

## Quick start

You need **Python 3.9 or newer**. Lua 5.3 is only needed to run the local tests.

```bash
git clone https://github.com/quefeps/bglx
cd bglx
python3 -m pip install -e .
```

If `bglx` is not on your `PATH`, use `python3 -m bglx` instead.

### 1. Inject a script

```bash
bglx inject g2041.zip -o g2041-bglx.zip --script my-script.lua
```

Or inject a whole folder. Every `*.lua` file in it is added in name order:

```bash
bglx inject g2041.zip -o g2041-bglx.zip --script premade/g2041
```

### 2. Put it on the device

The output is a normal game zip. You can copy it over the game archive yourself,
or let BGLX do it over adb:

```bash
bglx install g2041.zip --script my-script.lua --game-id g2041
```

Use `--dry-run` first if you want to see what would be copied without touching
the device.

A typical manual path is:

```
/sdcard/Android/data/com.sandboxol.blockymods.channel.official/files/Download/SandboxOL/BlockManv2/map_temp/g2041/g2041.zip
```

The game id in the folder name and the zip name must match.

### 3. Open the panel

Enter the room again. A small `bglx` button appears at the top center. Tap it
to open the panel. Drag the panel background to move it, or use the `move`
button to cycle through the anchor positions.

If you only want the scripts and no visible panel, inject with `--no-menu`.

## Writing a script

A BGLX script is a normal Lua file. The global `bglx` table already exists when
the script runs.

```lua
bglx.ready(function()
  bglx.log("BGLX is ready on %s", bglx.game)
end)

bglx.toggle("key.f1", "My toggle", function(on)
  bglx.log("toggle is now %s", tostring(on))
end)

bglx.action("key.f2", "My action", function()
  bglx.log("action clicked")
end)
```

`bglx.ready` waits until the game world and player are available. `toggle` and
`action` also add rows to the default panel, so you get a working UI without
building one yourself.

Keep values local inside scripts. Engine2 is strict about new globals; if you
really need one, use `rawset(_G, "name", value)`. The full API is in
[docs/API.md](docs/API.md).

### Custom panels

The default panel is driven by your toggles and actions. If you want your own
layout, `bglx.ui` gives you panels, text, buttons, colors and visibility
helpers:

```lua
bglx.ui_ready(function()
  local ui = bglx.ui
  local panel = ui.panel({ name = "my_panel", x = 20, y = 120, width = 260, height = 180 })
  ui.text(panel, "MY PANEL", 16, 12, 220, 30, { color = ui.theme.title })
  ui.button(panel, "run", 16, 56, 120, 40, function()
    bglx.log("button clicked")
  end)
end)
```

See [docs/API.md](docs/API.md) for the full UI surface.

## External scripts

You can install the zip once and keep editing scripts outside it. Put Lua files
in the game folder:

```
.../map_temp/g2033/bglx/scripts/*.lua
```

The runtime scans that folder when it is ready. After editing a file, run
`bglx.reload_external()` or use the `run` button in the panel header to open the
executor. The executor lists the current scripts and lets you run one with a
tap.

Push a folder over adb:

```bash
bglx push-scripts --game-id g2033 --script premade/g2033
```

If the game cannot list the script folder automatically, add a
`bglx/scripts/index.txt` with one file name per line next to the scripts.

## Premade scripts

The core is deliberately game-agnostic. Game-specific code lives in
`premade/<game>/` and is optional — nothing there is loaded automatically.

```bash
bglx inject g2033.zip -o g2033-bglx.zip --script premade/g2033
```

The repository includes:

```
premade/
  template/     a minimal starting point
  g2033/        Anime Fighting Simulator surface
  g2021/        zero-price box experiment
```

Use the game id as the folder name. Keep packet names, keys, GUI paths and map
names inside that folder, not in the shared runtime. To make a ready-made
feature table appear in the default panel, use:

```lua
bglx.register_features(bglx.g2033.features)
```

More detail is in [premade/README.md](premade/README.md).

## Compatibility and status

This is a working base layer, not a finished product.

- The plugin path has been loaded in a live g2033 room.
- The packer and runtime are tested against real engine2 packages in a headless
  host.
- The local corpus has 31 packs across several loading styles. All of them pass
  the structural audit and a temporary plugin injection.
- Some individual server actions still need their own live checks. A feature
  being present in a surface does not mean every game will accept it.

Run the audit on a package or on the whole local corpus:

```bash
bglx audit --all ../engine2-packs-work/zips --inject-check
```

The runtime carries small profiles for known packs. Profiles describe loading
and UI differences; the core does not require one to work.

Not included:

- no built-in gameplay cheats
- no native or kernel hooks
- no promise that a modified archive passes every anti-cheat build
- no support for engine1 packages

## Tests

```bash
BGLX_LUA=/path/to/lua5.3 python3 -m unittest discover -s tests -v
```

The suite covers the packer, a real g2041 package, a real g2033 package, the
strict engine2 host, keys, timers, packet taps, hooks, events, the panel and the
external script path.

You can run the Lua part by itself:

```bash
/path/to/lua5.3 tests/test_runtime.lua .
```

## Project layout

```
bglx/                  Python packer and CLI
bglx/runtime/client/   Lua runtime copied into the game archive
premade/               optional game-specific scripts
examples/              small engine2-wide examples
tests/                 Python tests, Lua tests and the g2041 host
docs/                  API, injection, vectors, compatibility and detection notes
```

## Documentation

| Guide | What it covers |
|---|---|
| [API](docs/API.md) | every public `bglx` call, with examples |
| [Architecture](docs/ARCHITECTURE.md) | module map, data flow and where changes belong |
| [Style](docs/STYLE.md) | naming, formatting and testing rules |
| [Injection](docs/INJECTION.md) | the exact loader path and why it works |
| [Vectors](docs/VECTORS.md) | plugin, client and external script modes |
| [Compatibility](docs/COMPATIBILITY.md) | the 31-pack test corpus |
| [Developer](docs/DEVELOPER.md) | local workflow and tests |
| [Detection](docs/DETECTION.md) | what a modified archive looks like |
| [Engine1 g1001 lab](labs/engine1-g1001/README.md) | separate client-plugin experiment; **not** part of the engine2 core |

## Credits

CeriumCore by LuniEclipse showed that the `lua/client/<name>/init.lua` slot is
usable on engine2. The `client` mode follows that idea. No CeriumCore code is
included.

The engine2 load order, strict globals, timer signatures and packet shape come
from the decompiled 3.33.1 engine research tree. The runtime and packer are
written for this project.

## License and attribution

MIT. You can use, modify and redistribute BGLX, including commercially. Any
redistribution or derivative must keep the copyright notice and the MIT
permission notice, and must credit **quefep** as the original author.

See [LICENSE](LICENSE) and [NOTICE](NOTICE).
