-- Engine2 entry points used by bglx. This is data, not a second loader.
--
-- The runtime itself is shared by every vector. The packer writes one of these
-- entry layouts and the game surface stays in premade/<game>/.

return {
  {
    id = "plugin",
    order = 10,
    entry = "plugin/bglx/lua/main.lua",
    loader = "common/plugin_manager.lua",
    scope = "engine2 map package",
    default = true,
    description = "Loaded before the game's lua/main.lua. Works for client and server scans; bglx exits on the server.",
  },
  {
    id = "client",
    order = 20,
    entry = "lua/client/bglx/init.lua",
    loader = "lua/client/<name>/init.lua",
    scope = "engine2 map package",
    default = false,
    description = "The older client layout used by CeriumCore-style packages. Useful when a pack does not scan plugin/.",
  },
  {
    id = "external",
    order = 30,
    entry = "<game>/bglx/scripts/*.lua",
    loader = "bglx.external",
    scope = "installed runtime",
    default = false,
    description = "Hot scripts after the zip bootstrap. Edit files and call bglx.reload_external().",
  },
}
