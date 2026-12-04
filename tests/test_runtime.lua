-- Runtime tests. Run from the repo root:
--   BGLX_LUA=/path/to/lua5.3 python -m unittest discover -s tests -v
-- or directly:
--   /path/to/lua5.3 tests/test_runtime.lua .

local root = arg[1] or "."
package.path = root .. "/bglx/runtime/?.lua;" .. package.path

local M = dofile(root .. "/tests/host_g2041.lua")
M.install({ strict = true })

local original_io_open = io.open
local original_package_path = package.path

local passed = 0
local failed = 0

local function check(name, condition, detail)
  if condition then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

local X = require("client.bglx.init")
M.advance(250)

check("core loaded", X ~= nil)
check("global set", _G.bglx == X)
check("version", type(X.version) == "string" and X.version ~= "")
local profiles = require("client.bglx.profiles")
check("profiles", profiles.g2033 and profiles.g2033.archetype == "module" and profiles.g2041 and profiles.g2041.archetype == "lua-first")
check("vectors", type(X.vectors) == "table" and #X.vectors >= 3)
check("default vector", X.vector == "plugin", X.vector)
check("ready", X.diagnostics().ready == true)
check("ui ready", X.diagnostics().ui_ready == true)
check("quiet boot", M.lib_logs == 0, M.lib_logs)
check("io.open untouched", io.open == original_io_open)
check("package.path untouched", package.path == original_package_path)
check("sendPacket untouched at boot", X.diagnostics().send_hooked == false)

-- Panel exists and starts closed.
check("menu panel", M.widget("bglx_panel") ~= nil)
check("menu launcher", M.widget("bglx_launcher") ~= nil)
check("panel hidden", M.widget("bglx_panel") and M.widget("bglx_panel").visible == false)
local menu_visible = nil
local menu_visibility = X.on("menu.visibility", function(value) menu_visible = value end)
M.click("bglx_launcher")
check("launcher opens panel", M.widget("bglx_panel") and M.widget("bglx_panel").visible == true)
check("menu visibility event", menu_visible == true, menu_visible)
local before_move = M.widget("bglx_panel").area
X.menu.cycle_position()
check("move preset", M.widget("bglx_panel").area ~= before_move)
X.menu.close()
check("close hides panel", M.widget("bglx_panel").visible == false)
check("menu visibility close event", menu_visible == false, menu_visible)
menu_visibility.off()
local run_button = M.widget("bglx_executor_open")
check("executor shortcut", run_button ~= nil)
if run_button then
  M.click_widget(run_button)
  check("executor opens", M.widget("bglx_executor") ~= nil)
  X.executor.close()
end

-- Named events.
local event_value = nil
local eh = X.on("unit.event", function(value) event_value = value end)
X.emit("unit.event", 7)
check("event handler", event_value == 7)
eh.off()
X.emit("unit.event", 8)
check("event off", event_value == 7)

-- Timers.
local ticks = 0
local timer = X.every(100, function() ticks = ticks + 1 end)
M.advance(350)
check("every timer", ticks >= 3, ticks)
timer.cancel()
local frozen = ticks
M.advance(250)
check("timer cancel", ticks == frozen, ticks)

local after_fired = false
X.after(60, function() after_fired = true end)
M.advance(100)
check("after timer", after_fired == true)

-- Key binding.
local key_hits = 0
X.key("key.f1", function() key_hits = key_hits + 1 end)
M.advance(60)
M.press("key.f1")
check("key bind", key_hits == 1)

-- Toggles are also menu rows.
local states = {}
local toggle = X.toggle("key.f2", "Test toggle", function(on)
  states[#states + 1] = on
end, { default = false })
M.advance(60)
M.press("key.f2")
check("toggle on", toggle.value == true and states[1] == true)
M.press("key.f2")
check("toggle off", toggle.value == false and states[2] == false)
local rows = X.menu.rows()
local toggle_row = rows[1] and rows[1].button
check("toggle has menu row", toggle_row ~= nil)
if toggle_row then
  M.click_widget(toggle_row)
  check("row click toggles", toggle.value == true and states[3] == true)
  check("row label updates", type(toggle_row.text) == "string" and toggle_row.text:find("%[ON") ~= nil, toggle_row.text)
end

-- Actions.
local actions = 0
local action = X.action("key.f3", "Test action", function() actions = actions + 1 end)
M.advance(60)
M.press("key.f3")
check("action key", actions == 1)
rows = X.menu.rows()
local action_row = rows[2] and rows[2].button
check("action has menu row", action_row ~= nil)
if action_row then
  M.click_widget(action_row)
  check("action click", actions == 2)
end

-- Packet taps are installed lazily and removed cleanly.
local original_send = Me.sendPacket
local seen = {}
local tap = X.on_send(function(packet)
  seen[#seen + 1] = packet.pid
  packet.touched = true
end)
local filter_tap = X.on_send("Other", function(packet) seen[#seen + 1] = packet.pid end)
M.advance(60)
check("send hook installed", Me.sendPacket ~= original_send)
X.send({ pid = "UnitTest" })
check("send tap", seen[1] == "UnitTest", seen[1])
check("send mutation", M.sent[#M.sent].touched == true)
X.send({ pid = "Other" })
check("send filter", seen[2] == "Other", seen[2])
tap.off()
check("send hook stays for second listener", Me.sendPacket ~= original_send)
filter_tap.off()
local single = X.on_send(function() end)
single.off()
check("send hook restored", Me.sendPacket == original_send)

-- Explicit hook / restore.
local object = { value = 1 }
function object:add(amount)
  self.value = self.value + amount
  return self.value
end
local hook = X.hook(object, "add", function(original, self, amount)
  return original(self, amount) * 10
end)
check("hook result", object:add(2) == 30)
hook.restore()
check("hook restore", object:add(2) == 5)

-- Script chunks.
check("script result", X.script("return 40 + 2", "unit") == 42)
local bad, bad_err = X.script("this is not lua", "unit-bad")
check("script compile error", bad == nil and bad_err ~= nil)
check("script error buffered", X.diagnostics().log.error > 0)

-- ui_ready after the fact.
local ui_late = false
X.ui_ready(function() ui_late = true end)
M.advance(60)
check("ui_ready late", ui_late == true)

check("send hook still clean", Me.sendPacket == original_send)
check("no logcat output", M.lib_logs == 0, M.lib_logs)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
