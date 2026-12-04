-- External runner test.
--   lua tests/test_external.lua .

local root = arg[1] or "."
package.path = root .. "/bglx/runtime/?.lua;" .. package.path

local temp = "/tmp/bglx-external-test"
os.execute("rm -rf " .. temp)
os.execute("mkdir -p " .. temp .. "/bglx/scripts")

local function write(path, text)
  local file = assert(io.open(path, "wb"))
  file:write(text)
  file:close()
end

write(temp .. "/bglx/scripts/index.txt", "one.lua\n")
write(temp .. "/bglx/scripts/one.lua", [[
rawset(_G, "external_runs", (rawget(_G, "external_runs") or 0) + 1)
bglx.on_unload(function() rawset(_G, "external_unloaded", true) end)
bglx.toggle("key.f9", "External test", function() end)
]])

local M = dofile(root .. "/tests/host_g2041.lua")
M.install({ strict = true, game_root = temp })

local X = require("client.bglx.init")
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

check("scripts dir", X.external.scripts_dir() == temp .. "/bglx/scripts/")
check("script list", #X.external.list() == 1 and X.external.list()[1] == "one.lua")
check("external auto load", rawget(_G, "external_runs") == 1, rawget(_G, "external_runs"))
check("external toggle registered", #X.toggles == 1)

write(temp .. "/bglx/scripts/one.lua", [[
rawset(_G, "external_second", true)
]])
X.reload_external()
check("reload unload", rawget(_G, "external_unloaded") == true)
check("reload run", rawget(_G, "external_second") == true)
check("reload removes old toggle", #X.toggles == 0)

local panel = X.open_executor()
check("executor panel", panel ~= nil and M.widget("bglx_executor") ~= nil)
check("executor rows", #X.external.list() == 1)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
