-- g2033 panel bootstrap.
--
-- The game's actionControl window owns the movement joystick and the skill
-- buttons. It is hidden while the bglx panel is open so a touch on a panel row
-- cannot be delivered as movement input. Closing the panel restores it.
bglx.ready(function()
  if not bglx.g2033 then
    bglx.error("g2033 surface missing")
    return
  end
  bglx.register_features(bglx.g2033.features)
  bglx.log("g2033 panel features registered: %d", #bglx.g2033.features)
end)

local function action_control()
  if UI == nil or type(UI.getWnd) ~= "function" then return nil end
  local ok, window = pcall(UI.getWnd, UI, "actionControl")
  if not ok or window == nil then return nil end
  return window
end

local function root_of(window)
  if window == nil then return nil end
  local root = window._root
  if root then return root end
  if type(window.root) == "function" then
    local ok, value = pcall(window.root, window)
    if ok and value then return value end
  end
  return window
end

local function set_action_control(visible)
  local window = action_control()
  if not window then return false end
  local root = root_of(window)
  local ok = pcall(function() root:SetVisible(visible) end)
  if not ok then pcall(function() window:SetVisible(visible) end) end
  return ok
end

local hidden = false
local hide_timer

local function apply_controls()
  if hidden then set_action_control(false) end
end

bglx.on("menu.visibility", function(open)
  hidden = open and true or false
  if hide_timer then
    pcall(hide_timer.cancel, hide_timer)
    hide_timer = nil
  end
  set_action_control(not hidden)
  if hidden then
    -- Some game windows are reopened by the scene on the next frame. Keep the
    -- joystick hidden while the panel is open instead of relying on one call.
    hide_timer = bglx.every(250, apply_controls)
  end
end)
