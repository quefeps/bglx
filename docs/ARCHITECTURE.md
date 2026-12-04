# Architecture

This page is the map for people changing bglx. It explains what each part owns,
which way data flows, and where a new feature belongs. It deliberately describes
the *shape* of the code rather than every function; the API reference is in
[API.md](API.md) and the loader details are in [INJECTION.md](INJECTION.md).

## 1. Two halves

BGLX is a packer plus a runtime.

```
┌────────────────────────────── Python side ──────────────────────────────┐
│  cli.py        command line, argument names, user-facing output         │
│  pack.py       read/write an engine2 zip, inject/eject/verify bglx      │
│  audit.py      read-only package inspection and inject smoke test        │
│  device.py     adb install plans and external-script push               │
│  errors.py     shared exception hierarchy                               │
└──────────────────────────────────────────────────────────────────────────┘
                                   │
                                   │ writes plugin/bglx/... or lua/client/bglx/...
                                   ▼
┌───────────────────────────── Lua side (inside the zip) ──────────────────┐
│  init.lua      entry point, guards the server side                      │
│  core.lua      public bglx table, lifecycle, script loading             │
│  compat.lua    engine-specific calls: readiness, timers, keys, packets  │
│  events.lua    named events with handles                                 │
│  ui.lua        GUI primitives and theme                                  │
│  menu.lua      default panel built from toggles/actions                  │
│  executor.lua  small file-runner window                                  │
│  external.lua  scripts stored outside the zip                            │
│  log.lua       quiet in-memory logger                                    │
│  util.lua      dependency-free helpers                                   │
│  vectors.lua   descriptions of the supported entry points                │
│  profiles.lua  known engine2 package facts                               │
└──────────────────────────────────────────────────────────────────────────┘
```

The Python side knows how to build a package; the Lua side knows how to live in
one. They must not depend on each other's private details.

## 2. Injection flow

```
source.zip
   │  pack.inject()
   ├─ validate engine2 markers
   ├─ collect user scripts and compile module names
   ├─ copy runtime Lua files
   ├─ write build.lua and scripts/index.lua
   ├─ refresh checksums.md5 for every added/replaced file
   └─ write output.zip with directory entries
```

Important invariants:

- The source archive is never modified.
- The game's `lua/main.lua` and `lua/script_client/main.lua` are not written.
- Every file BGLX adds or replaces has a checksum entry.
- A re-inject replaces the old BGLX files instead of merging two layouts.
- The output is a normal zip; device installation is a separate concern.

`pack.inject()` returns an `InjectResult` dataclass. `pack.verify()` returns
`(errors, warnings)` rather than raising for bad content, because `verify` is
also used by the CLI to report every problem it can find.

## 3. Runtime boot

1. The engine loads `plugin/bglx/lua/main.lua` (default) or
   `lua/client/bglx/init.lua` (fallback).
2. The entry refuses to run on the server side.
3. `core.lua` waits until `World`, `Lib`, `World.CurWorld` and `Me.sendPacket`
   exist.
4. `core.lua` loads the embedded scripts listed in `scripts/index.lua`.
5. If enabled, `menu.lua` builds the panel from the toggle and action
   registries.
6. If enabled, `external.lua` loads files from the game's `bglx/scripts` folder.

The entry point does not touch the game's own main script. That is why the
packer can support source and bytecode entry files with the same runtime.

## 4. Public object model

### Python

| Name | Kind | Responsibility |
|---|---|---|
| `PackError`, `DeviceError`, `AuditError` | exceptions | expected user-facing failures |
| `InjectResult` | dataclass | source/output/game/mode and a list of changed files |
| `InstallPlan` | dataclass | commands needed to push one archive |
| `PushScriptsPlan` | dataclass | commands needed to push external scripts |

All three result objects are intentionally plain data. They do not run commands
or hold open files, which makes them easy to print, test and serialize.

### Lua

| Name | Kind | Responsibility |
|---|---|---|
| `bglx` | table | the only new global; public API |
| `bglx.ui` | module | widget creation and theme |
| `bglx.events` | module | named event bus |
| `bglx.external` | module | outside-the-zip scripts |
| `bglx.executor` | module | optional file-runner panel |
| `bglx.profile` | data | facts for the current game |
| `bglx.profiles` | data | the generated engine2 profile table |

Scripts should depend on the public `bglx` table, not on `core.lua` internals or
on a game id.

## 5. Where a change belongs

| Change | Put it here |
|---|---|
| new CLI flag or output | `bglx/cli.py` |
| new archive rule | `bglx/pack.py` |
| new package audit field | `bglx/audit.py` |
| new device path or adb step | `bglx/device.py` |
| new generic script API | `runtime/client/bglx/core.lua` + `docs/API.md` |
| engine-build workaround | `runtime/client/bglx/compat.lua` or `ui.lua` |
| new widget/theme | `runtime/client/bglx/ui.lua` |
| game-specific feature | `premade/<game>/` |
| new loader layout | `pack.py` + `docs/VECTORS.md` + a test |

If a helper mentions a game id, it is in the wrong place.

## 6. Error policy

- Expected user mistakes raise `PackError` or `DeviceError`.
- `verify` and `audit` collect problems and return them; they do not abort the
  whole run for one bad file.
- Lua engine calls are wrapped with `pcall` or `util.method`; a missing method
  should degrade to a harmless result, not crash the room.
- The CLI catches `BglxError` and returns exit code 2. Unexpected Python
  exceptions are allowed to surface as bugs.

## 7. How to add a new loader vector

1. Add the path/layout to `pack.runtime_files()` and `pack.inject()`.
2. Add a `vectors.lua` entry so scripts can inspect `bglx.vectors`.
3. Add a fixture or a temporary zip test.
4. Update `docs/VECTORS.md` and `docs/INJECTION.md`.
5. Make `verify()` understand the new entry point.

Do not add a second runtime fork. The goal is one runtime with several ways to
reach it.

## 8. How to add a script-facing API

1. Put the generic behaviour in `core.lua`; put engine-specific calls in
   `compat.lua`.
2. Return a handle with `off()`/`cancel()` when the API creates a lasting
   listener or timer.
3. Track handles created during an external load so `reload_external()` can
   release them.
4. Document it in `docs/API.md`.
5. Add a Lua test in `tests/test_runtime.lua`.

## 9. How to add a game surface

1. Create `premade/<game>/`.
2. Keep packet ids, keys, asset paths and map names inside that folder.
3. Build a data table (`features`, `actions`) rather than creating widgets at
   load time.
4. Use `bglx.register_features(surface.features)` for the default panel.
5. Add a README that distinguishes live-tested behaviour from static analysis.
6. Use `bglx inject ... --script premade/<game>` or `push-scripts`.

## 10. Testing map

| Layer | Test |
|---|---|
| packer | `tests/test_pack.py` |
| engine2 audit | `tests/test_all_packs.py` |
| injection chain | `tests/test_injection_chain.py` |
| device plans | `tests/test_device.py` |
| runtime | `tests/test_runtime.lua` |
| game surfaces | `tests/test_g20xx*.lua` |

Run the full Python suite with a Lua 5.3 binary:

```bash
BGLX_LUA=/path/to/lua5.3 python3 -m unittest discover -s tests -v
```

When a test needs a real archive and the fixture is missing, it should skip, not
fail. A clean clone must still be able to run the packer and Lua tests.

## 11. Engine 1 is not part of this core

The current runtime is an engine2 package loader. Engine1 content uses a
different container (`res.pack` + `sandboxol`), a different loader and a
different set of globals. Keep any engine1 experiment in a separate lab until it
has its own tests, installer and security notes. Do not quietly mix its file
formats into `pack.py`. The current probe is in
[`labs/engine1-g1001`](../labs/engine1-g1001/README.md).
