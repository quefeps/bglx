-- Boot the bglx files that were injected into a real g2041 package.
--
--   lua tests/test_injected_g2041.lua <lua-root> <repo-root> <mode> <game-root>
--
-- plugin mode uses the same loader shape as common/plugin_manager.lua:
-- plugin/bglx/lua/main.lua runs in an env with __index=_G and a prefixed
-- require. client mode just requires client.bglx.init from lua/.
--
-- game-root is the extracted package root (the directory with plugin/ and lua/).

local lua_root = arg[1] or error("missing lua root")
local repo_root = arg[2] or "."
local mode = arg[3] or "plugin"
local game_root = arg[4] or error("missing game root")
local expected_game = arg[5] or "g2041"

local M = dofile(repo_root .. "/tests/host_g2041.lua")
M.install({ strict = true })

local original_io_open = io.open
local original_package_path = package.path
local passed, failed = 0, 0

local function check(name, condition, detail)
  if condition then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

local X

if mode == "plugin" then
  -- Minimal plugin_manager stand-in: env.require prepends plugin.bglx.lua.
  local env = setmetatable({}, { __index = _G })
  local cache = {}
  function env.require(name)
    local full = "plugin.bglx.lua." .. name
    if cache[full] then return cache[full] end
    local rel = full:gsub("%.", "/") .. ".lua"
    local path = game_root .. "/" .. rel
    local chunk, err = loadfile(path, "t", env)
    assert(chunk, err)
    local module = chunk()
    cache[full] = module
    return module
  end

  local chunk, err = loadfile(lua_root .. "/main.lua", "t", env)
  assert(chunk, err)
  X = chunk()
else
  package.path = lua_root .. "/?.lua;" .. package.path
  X = require("client.bglx.init")
end

M.advance(300)

check("bglx loaded", X ~= nil)
check("global set", rawget(_G, "bglx") == X)
check("game id", X.game == expected_game, X.game)
check("profile", type(X.profile) == "table" and X.profile.archetype ~= "unknown", X.profile and X.profile.archetype)
check("ready", X.diagnostics().ready == true)
check("ui ready", X.diagnostics().ui_ready == true)
check("quiet", M.lib_logs == 0, M.lib_logs)
check("io.open untouched", io.open == original_io_open)
if mode == "plugin" then
  -- The client-mode test has to add lua/ to package.path so it can require the
  -- module directly. That is the test harness, not the runtime.
  check("package.path untouched", package.path == original_package_path)
end
check("sendPacket untouched", X.diagnostics().send_hooked == false)

-- hello.lua wrote into the in-memory log when it ran.
local found_hello = false
for _, line in ipairs(X.log.recent(20)) do
  if line:find("hello from", 1, true) then found_hello = true end
end
check("bundled script ran", found_hello)

-- toggle.lua bound key.f6 and emits example.toggle.
local toggle_value = nil
X.on("example.toggle", function(value) toggle_value = value end)
M.advance(100)
M.press("key.f6")
check("bundled toggle on", toggle_value == true, toggle_value)
M.press("key.f6")
check("bundled toggle off", toggle_value == false, toggle_value)

-- The panel is built by the injected menu module, not by the test.
check("panel built", M.widget("bglx_panel") ~= nil)
check("launcher built", M.widget("bglx_launcher") ~= nil)
check("toggle row", #X.menu.rows() >= 1)

-- A send listener installs and uninstalls on demand. The target is the Player
-- class, so this also checks the hook survives the Me indirection.
local original_send = Me.sendPacket
local tap = X.on_send(function(packet, resp) packet.unit = true end)
M.advance(60)
check("send hook on", Me.sendPacket ~= original_send)
X.send({ pid = "UnitTest" }, function() end)
check("send hook fired", M.sent[#M.sent] and M.sent[#M.sent].unit == true)
tap.off()
check("send hook off", Me.sendPacket == original_send)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
