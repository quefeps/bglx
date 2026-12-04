-- Load the real engine2 common/plugin_manager.lua against an injected mini
-- package. This checks the path and environment, not just a hand-written mock.
--
--   lua tests/test_real_plugin_manager.lua <game-root> <engine-src> <repo>

local game_root = arg[1] or error("missing game root")
local engine_src = arg[2] or error("missing engine source")
local repo = arg[3] or "."

package.path = repo .. "/bglx/runtime/?.lua;" .. package.path

local M = dofile(repo .. "/tests/host_g2041.lua")
M.install({ strict = true, game_root = game_root })

-- The real plugin manager uses Lib.dir. Keep the list small and deterministic.
Lib.dir = function(_, _)
  local names = { "bglx", "myplugin" }
  local index = 0
  return function()
    index = index + 1
    if names[index] then return names[index], "directory" end
  end
end

local manager = dofile(engine_src .. "/common/plugin_manager.lua")
manager:loadGamePlugins()
M.advance(300)

local passed, failed = 0, 0
local function check(name, condition, detail)
  if condition then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

check("bglx loaded by real plugin manager", bglx ~= nil)
check("plugin ran before game main", rawget(_G, "game_main_saw_bglx") == true)
check("game main loaded", rawget(_G, "game_main_loaded") == true)
check("ready", bglx and bglx.diagnostics().ready == true)
check("panel built", M.widget("bglx_panel") ~= nil)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
