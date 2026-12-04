-- Boot the plugin layout with premade/g2033 and check that the surface is
-- present. The surface must not build a panel by itself.
--
--   lua tests/test_injected_g2033_surface.lua <plugin-lua-root> <repo> <game-root>

local lua_root = arg[1] or error("missing lua root")
local repo_root = arg[2] or "."
local game_root = arg[3] or error("missing game root")

local M = dofile(repo_root .. "/tests/host_g2041.lua")
M.install({ strict = true })

local env = setmetatable({}, { __index = _G })
local cache = {}
function env.require(name)
  local full = "plugin.bglx.lua." .. name
  if cache[full] then return cache[full] end
  local path = game_root .. "/" .. full:gsub("%.", "/") .. ".lua"
  local chunk, err = loadfile(path, "t", env)
  assert(chunk, err)
  local module = chunk()
  cache[full] = module
  return module
end

local chunk, err = loadfile(lua_root .. "/main.lua", "t", env)
assert(chunk, err)
local X = chunk()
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

check("core", X ~= nil)
check("game", X.game == "g2033", X.game)
check("surface", type(bglx.g2033) == "table")
check("surface features", #bglx.g2033.features >= 25)
check("surface no panel", bglx.g2033.panel == nil)

bglx.g2033.actions.set_number("hurtSub", 0)
check("surface packet", M.sent[#M.sent] and M.sent[#M.sent].pid == "EntityValue")
check("surface players", #bglx.g2033.actions.players() == 2)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
