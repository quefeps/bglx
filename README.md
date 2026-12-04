# bglx

**Blockman GO Lua eXecutor** — a small Lua runtime and packer for engine2 maps.

bglx puts a normal Lua environment inside an engine2 map archive, loads your
scripts, and gives them a stable set of bindings for keys, timers, events,
packets, hooks and a simple panel. It does not touch the game's own Lua entry
files, so it works whether `lua/main.lua` is source or Lua 5.3 bytecode.

Unofficial. Not affiliated with Sandboxol or Blockman GO. Use at your own risk.

- Author: [quefep](https://github.com/quefeps)
- Discord: https://discord.gg/KWumB8hkBp
- License: MIT

## Status

This is the base layer, not a finished cheat menu.

What is in place and tested:

- plugin-mode load from `plugin/bglx/lua/main.lua` (the loader
  `common/plugin_manager.lua` calls), plus a `lua/client/bglx/init.lua` mode
- script loading from the injected archive
- key binds, toggles, actions, timers, named events, hooks and lazy packet taps
- a small panel that lists whatever scripts registered
- a Python packer with `inject`, `verify`, `list` and `eject`
- checksum refresh for every file bglx adds
- offline boot tests against real **Anime All Star (g2041)** and **Anime
  Fighting Simulator (g2033)** packages; g2041 runs in both modes, g2033 in
  plugin mode

What is not:

- no built-in ESP, fly, speed or economy features; those belong in scripts
- no device-wide native hooking; this is Lua-side only
- no guarantee that a modified archive is invisible to every anti-cheat build

## Install

Requires Python 3.9+ and a Lua 5.3 interpreter to run the tests.

```bash
git clone https://github.com/quefeps/bglx
cd bglx
python3 -m pip install -e .
```

If `bglx` is not on your `PATH` after install, `python3 -m bglx ...` works the
same way.

Inject one or more scripts into a game zip:

```bash
bglx inject g2041.zip -o g2041-bglx.zip --script examples/hello.lua
```

Copy the output over the game's archive (keep a backup of the original):

```
/sdcard/Android/data/com.sandboxol.blockymods.channel.official/files/Download/SandboxOL/BlockManv2/map_temp/g2041/g2041.zip
```

Some installs use `com.sandboxol.blockymods` without `.channel.official`. The
folder name and the zip name must match the game id (`g2041/g2041.zip`).

Enter the room again. A small `bglx` button appears. Tap it to open the panel.
With `--no-menu` the panel is skipped and scripts still run.

### Injection modes

The default is `--mode plugin`:

```
plugin/bglx/lua/main.lua          <- entry, loaded by common/plugin_manager.lua
plugin/bglx/lua/client/bglx/...   <- runtime and scripts
```

`client/loader.lua` and `common/plugin_manager.lua` in the 3.33.1 engine tree
scan `plugin/` and load `plugin/<name>/lua/main.lua` before the game's own
`lua/main.lua`. That is the path this mode uses. The server scans the same
directory, so the entry returns immediately when `World.isClient` is false.

`--mode client` writes the older CeriumCore-shaped layout instead:

```
lua/client/bglx/init.lua
lua/client/bglx/...
```

Use it when a map package is known to load `lua/client/<name>/init.lua`. Both
modes are covered by the g2041 test; plugin mode is the default because the
engine source actually calls it.

## Writing a script

A script is a normal Lua file. The global `bglx` is already there when it loads.

```lua
-- run after World/Lib/Me exist
bglx.ready(function()
  bglx.log("loaded on %s", bglx.game)
end)

-- a toggle is added to the panel and bound to a key
bglx.toggle("key.f1", "Fly", function(on)
  -- your game call here
end)

-- a one-shot action
bglx.action("key.f2", "Heal", function()
  bglx.send({ pid = "SomePacket" })
end)

-- a repeating timer, in milliseconds
local timer = bglx.every(1000, function()
  bglx.log("tick")
end)
```

Put the file somewhere and pass it with `--script`. A directory is also
accepted; all `*.lua` files in it are added in name order.

```bash
bglx inject g2041.zip -o g2041-bglx.zip --script my-scripts/
```

Re-injecting over an already patched archive replaces the old bglx tree. Add
`--force` when the input already contains bglx.

## API

| Call | What it does |
|---|---|
| `bglx.ready(fn)` | run when `World`, `Lib` and `Me` exist |
| `bglx.ui_ready(fn)` | run when the GUI root exists |
| `bglx.after(ms, fn)` | one-shot timer; returns a handle with `cancel()` |
| `bglx.every(ms, fn)` | repeating timer; returns a handle with `cancel()` |
| `bglx.key("key.f1", fn)` | raw key bind |
| `bglx.toggle(key, label, fn, opts)` | on/off state, key bind and panel row |
| `bglx.action(key, label, fn, opts)` | button/action row and optional key bind |
| `bglx.on(name, fn)` / `bglx.emit(name, ...)` | named events |
| `bglx.bind(name, fn)` | alias for `bglx.on` |
| `bglx.hook(table, "method", fn)` | wrap a method; handle has `restore()` |
| `bglx.on_send(fn)` / `bglx.on_send("pid", fn)` | outgoing packet tap |
| `bglx.send(packet, resp)` | `Me:sendPacket(packet, resp)` with the usual guards |
| `bglx.script(source, name)` | compile and run a chunk now |
| `bglx.log(...)`, `bglx.warn(...)`, `bglx.error(...)` | quiet in-memory log |
| `bglx.log.recent(n)` | read the last n lines |
| `bglx.log.dump(path)` | write the buffer to a file, on demand |

Full signatures are in [`docs/API.md`](docs/API.md).

## What it touches

For a normal boot with no packet scripts:

- no edits to `lua/main.lua` or `lua/script_client/main.lua`
- no custom `package.path`, no `io.open` replacement, no native modules
- no logcat or `print` output (`--verbose` changes that)
- no `Me.sendPacket` wrapper until a script calls `bglx.on_send`
- `checksums.md5` entries are added for every new file

The panel is created through the same GUI API the game uses. The `plugin/`
manager prints one `load lua file success! plugin.bglx.lua.main` line, which is
the same line it prints for every plugin it loads. The directory name is the
obvious signature: `plugin/bglx/` (or `lua/client/bglx/` in client mode).

## Anti-cheat notes

This is a Lua-side loader, not a kernel bypass.

What helps:

- entry files stay byte-identical, so entry-hash checks don't see a change
- checksums are kept consistent
- the loader is quiet by default
- packet hooks are installed lazily and removed when the last listener leaves
- no native globals are added and no engine module is monkey-patched

What still exists:

- a modified zip contains extra entries; a check that hashes the whole archive
  would notice
- a client that inspects `_G.bglx` or script source will see it
- behaviour is still server-visible: impossible movement, packets at 50 Hz or
  currencies that do not match the real balance are not hidden by bglx
- screenshots see the panel

Keep scripts subtle and use the smallest feature set that does the job. The
longer version is in [`docs/DETECTION.md`](docs/DETECTION.md).

## Engine2 notes

`docs/ENGINE2-NOTES.md` collects the parts that vary between games: GUI widget
names, timer APIs, key subscription, packet shape and the auto-load path. The
code that is allowed to care is `runtime/client/bglx/compat.lua` and
`runtime/client/bglx/ui.lua`.

## Layout

```
bglx/                    Python packer
bglx/runtime/client/     Lua files copied into the game zip
examples/                engine-agnostic script examples
tests/                   Python tests + g2041 headless host + Lua tests
docs/                    API, engine notes, detection notes
```

## Tests

```bash
# full suite (uses the g2041 package from the sibling workspace when present)
BGLX_LUA=/path/to/lua5.3 python3 -m unittest discover -s tests -v

# just the Lua runtime
/path/to/lua5.3 tests/test_runtime.lua .
```

The g2041 test injects into a copy of the real `g2041-gold-full.zip`, extracts
the Lua tree, boots it against `tests/host_g2041.lua`, and runs the bundled
scripts. It also checks that `lua/main.lua`, `lua/script_client/main.lua` and
`setting.json` are byte-for-byte unchanged.

## Credits

- [CeriumCore](https://github.com/LuniEclipse/CeriumCore) proved the engine2
  `lua/client/<name>/init.lua` slot is loadable and set the shape for a
  Lua-side core; that is the `client` mode here.
- The decompiled 3.33.1 engine tree (`common/plugin_manager.lua`,
  `client/loader.lua`, `common/preload.lua`) supplied the plugin load order,
  the strict `_G` metatable, `World.Timer` cancellation and the `Player:sendPacket`
  shape. That is why plugin mode is the default.
- The g2041/g2033/g2038/g2049/g2052/g2066 notes in this workspace supplied the
  real API names and the packet/handler examples.

If bglx saves you time, the Discord is the best place to say so or report what
broke: https://discord.gg/KWumB8hkBp
