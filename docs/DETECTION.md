# Detection notes

bglx is a Lua-side loader. It does not patch the APK, the native library or the
process. "Undetectable" is too strong; the useful question is what an engine2
build can see without doing something exotic.

## What bglx keeps clean

- **Entry files.** `lua/main.lua` and `lua/script_client/main.lua` are copied
  byte-for-byte. A check that hashes the entry does not see a change.
- **Checksums.** Every file bglx adds gets a correct `checksums.md5` entry. The
  existing game entries are left alone.
- **No global engine patches.** bglx does not replace `io.open`, `require`,
  `package.path` or any native module. `compat.lua` calls what is already there.
- **Strict `_G` safe.** The only new global is `bglx`, created with `rawset`
  because engine2's `common/preload.lua` makes ordinary global writes throw.
- **Quiet output.** A normal boot writes only to an in-memory buffer. There is no
  `print` and no `Lib.log` line unless `--verbose` is used.
- **Lazy packet hook.** `Me.sendPacket` is untouched until a script calls
  `bglx.on_send`. The last listener puts the original function back.
- **Guarded calls.** `pcall` is used around engine calls, so a build that lacks
  one API does not produce a stack trace in the game log.

## What is still visible

- The archive contains `plugin/bglx/...` (default) or `lua/client/bglx/...`.
  Any check that lists entries, hashes the whole zip, or compares against a
  server manifest will see them.
- `common/plugin_manager.lua` prints `load lua file success! plugin.bglx.lua.main`
  when plugin mode loads. It prints that for every plugin, but the name is
  still in the line.
- `_G.bglx` exists once the loader is running. A script can hide it with a
  metatable, but that is a compatibility trade-off; the current base keeps it
  simple.
- Script source and file names are in the package. If a check scans Lua source
  for words, it can find them.
- The panel is on screen when open.
- Behaviour is still server-visible. bglx does not make movement, combat,
  currency or packet rates look plausible; that is the script's job.

## Practical advice

- Prefer toggles over always-on loops.
- Do not send a packet faster than the server expects unless the handler is
  known to accept it.
- Do not set values the UI already displays to impossible numbers.
- Keep the panel closed when you are not using it; the toggle key still works.

## Checks that were looked at

From the engine1 notes (which may or may not exist in an engine2 build):

- client Lua length check (`doCheckFileLen`), not applied to new client modules
- `check_lua_hook`, which compares the source file of `io.open`, which bglx does not
  touch
- `check_illegal_lua_files`, which flags native globals that exist on the client but
  not the server; bglx adds no native globals
- movement and combat anti-cheat, native, report-only by default in the engine1
  config; still the real risk if a script is greedy

None of this is a promise. Treat it as a checklist to re-verify when the game
updates.
