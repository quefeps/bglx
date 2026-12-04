# Tests

```
python3 -m unittest discover -s tests -v
```

`tests/test_pack.py` builds a tiny engine2-shaped zip and checks the packer:
inject, verify, list, eject, re-inject, checksum refresh.

`tests/test_g2041.py` uses the real Anime All Star package from the sibling
workspace:

```
../BlockmanGO-App-Vault/engine2-g2041-gold/g2041-gold-full.zip
```

Point `BGLX_G2041` somewhere else if needed. The test injects into a copy,
extracts the Lua tree, and boots it with `tests/host_g2041.lua`.

`tests/test_g2033.py` does the same for Anime Fighting Simulator:

```
../BlockmanGO-App-Vault/engine2-g2033-hack/g2033_hack.zip
```

Set `BGLX_G2033` to another copy. It checks the bytecode `lua/main.lua` stays
identical and boots the plugin layout. A second test injects `premade/g2033`
and checks that `bglx.g2033` exists without creating a panel.

`tests/test_g2033_surface.lua` exercises the surface on its own: packets,
features, the player list, the kill lookup and `stop_all()`.

`tests/test_g2021_surface.lua` checks the Blocky Dungeons zero-price box path,
the buff packets and the currency probe. `tests/test_g2021.py` injects
`premade/g2021` into the real g2021 zip and verifies it.

`tests/test_runtime.lua` runs the runtime against the same host without touching
a zip:

```
BGLX_LUA=/path/to/lua5.3
$BGLX_LUA tests/test_runtime.lua .
```

The host is intentionally small. It mirrors the g2041 API shape (`Frame`,
`Text`, `Button`, `World.Timer`, `Lib.subscribeKeyDownEvent`, `Me.sendPacket`).
It is not a replacement for a real room test.

`tests/test_all_packs.py` audits the local 31-pack corpus at
`../engine2-packs-work/zips`. The fast pass classifies every zip. Set
`BGLX_ALL_PACKS=1` to inject and verify a temporary copy of all 31.

`tests/test_injection_chain.py` loads the real engine2
`common/plugin_manager.lua` from the local engine source, points it at an
injected mini package and checks that the plugin runs before the game
`lua/main.lua`. Set `BGLX_ENGINE_SRC` if the source tree is elsewhere.

`tests/test_external.lua` writes a temporary `bglx/scripts` folder, boots the
runtime with it, checks auto-load, checks `reload_external()` and checks the
executor panel. `tests/test_device.py` checks the adb command plans without
touching a device.
