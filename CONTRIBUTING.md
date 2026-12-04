# Contributing

Keep the core boring.

bglx is meant to be the layer every script can rely on. Game-specific calls
belong in scripts or in `runtime/client/bglx/compat.lua`, not in `core.lua`.

## Ground rules

- Lua 5.3 only. No `goto`, no Lua 5.4 syntax, no external Lua modules.
- Do not edit `lua/main.lua` in the packer. The plugin/client load path is the
  point.
- Remember engine2's strict `_G`: new globals need `rawset` (the only one bglx
  adds is `bglx` itself).
- Any new file added to the zip must get a checksums entry.
- Engine calls go through `pcall` or a small helper. A missing method should
  degrade, not crash the room.
- Keep default logging quiet. `--verbose` is opt-in.
- If you add an API, document it in `docs/API.md` and test it.

## Tests

```bash
BGLX_LUA=/path/to/lua5.3 python3 -m unittest discover -s tests -v
```

The g2041 test expects the sibling workspace:

```
../BlockmanGO-App-Vault/engine2-g2041-gold/g2041-gold-full.zip
```

Set `BGLX_G2041` to another copy if yours is elsewhere. The g2033 test uses
`../BlockmanGO-App-Vault/engine2-g2033-hack/g2033_hack.zip` and `BGLX_G2033`.
Both tests are skipped when the files are missing, so a clean clone still runs
the packer and Lua tests.

The Lua-only test is:

```bash
/path/to/lua5.3 tests/test_runtime.lua .
```

## Adding a game

Add a short section to `docs/ENGINE2-NOTES.md`: game id, package path, whether
the entry is source or bytecode, which widget names work, which key names the
game uses, and any touch-routing quirks. Then update the host in `tests/` only
if the API shape really differs.

## Style

See [docs/STYLE.md](docs/STYLE.md) for the full naming, formatting and testing
rules.

- Two-space Lua indentation.
- Local functions below the data they use.
- Comments explain *why*, not *what*.
- No fake compatibility claims. If something was only tested in a headless host,
  say so.

## Commits

Small commits with a plain message are fine:

```
loader: keep sendPacket untouched until a listener exists
packer: drop stale bglx scripts on re-inject
docs: note that g2049 did not route panel touches
```
