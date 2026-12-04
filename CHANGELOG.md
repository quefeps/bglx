# Changelog

## 0.1.0

First base layer.

- Lua runtime loaded from `lua/client/bglx/init.lua` on engine2
- keys, toggles, actions, timers, named events, method hooks
- lazy outgoing-packet taps
- quiet in-memory logging
- default panel driven by the toggle/action registries
- Python packer: `inject`, `verify`, `list`, `eject`
- checksum refresh for added files
- tests against a real g2041 package plus a g2041 headless host
