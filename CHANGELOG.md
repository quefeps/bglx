# Changelog

## 0.1.0

First base layer.

- plugin-mode runtime loaded from `plugin/bglx/lua/main.lua` by
  `common/plugin_manager.lua`
- client-mode runtime loaded from `lua/client/bglx/init.lua`
- engine2 strict `_G` support (`rawset` for the one new global)
- keys, toggles, actions, timers, named events, method hooks
- real timer cancellation through `LuaTimer:cancel` / `World.Timer`'s returned
  cancel function
- lazy outgoing-packet taps on `Player.sendPacket`, forwarding `resp`
- quiet in-memory logging
- default panel driven by the toggle/action registries
- Python packer: `inject`, `verify`, `list`, `eject`, `--mode plugin|client`
- checksum refresh for added files
- `premade/` for optional game-specific scripts; the core never reads it
- `premade/g2033` surface for Anime Fighting Simulator, with no built-in panel
- external `bglx/scripts` runner with `reload_external()` and a file panel
- `bglx install` and `bglx push-scripts` for adb workflows with a device backup
- runtime profiles for all 31 engine2 packs, generated from the local analysis
- `bglx audit` for one package or a whole corpus, with an optional inject check
- tests against real g2041 and g2033 packages, plus a strict-`_G` host
- all 31 packs pass audit and plugin injection in the local corpus
- MIT license with an explicit attribution notice
