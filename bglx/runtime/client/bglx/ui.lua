-- Engine2 GUI helpers.
--
-- Engine2 builds are not identical. Older packs create "Frame"/"Text"; newer
-- ones use "Layout"/"StaticText". Everything here tries the known names in
-- order and then quietly gives up. A missing widget is never allowed to take
-- the game down with it.

local util = require("client.bglx.util")

local M = {}

local counter = 0
local made = 0

local function manager()
  local value = GUIWindowManager and GUIWindowManager.instance
  if type(value) == "function" then
    local ok, resolved = pcall(value)
    if ok then value = resolved end
  end
  return value
end

local function gui_system()
  local value = GUISystem and GUISystem.instance
  if type(value) == "function" then
    local ok, resolved = pcall(value)
    if ok then value = resolved end
  end
  return value
end

function M.root()
  local system = gui_system()
  if not system then return nil end
  local ok, root = pcall(function() return system:GetRootWindow() end)
  if ok then return root end
  return nil
end

function M.size()
  local root = M.root()
  if not root then return 1280, 720 end
  local ok, size = pcall(function() return root:GetPixelSize() end)
  if ok and size then
    local width = size.x or size.width
    local height = size.y or size.height
    if type(width) == "number" and type(height) == "number" and width > 0 then
      return width, height
    end
  end
  return 1280, 720
end

-- CEGUI window names are identifiers; a label like "Example toggle" is not a
-- safe name. Keep user-facing text out of the name and sanitize anything that
-- does come from a script.
function M.safe_name(value)
  return (tostring(value or "w"):gsub("[^0-9A-Za-z_%-%.]", "_"))
end

function M.unique(prefix)
  counter = counter + 1
  return string.format("bglx_%s_%d", M.safe_name(prefix or "w"), counter)
end

-- kinds is an ordered list of engine type names, e.g. {"StaticText", "Text"}.
function M.make(kinds, name)
  local mgr = manager()
  if not mgr then return nil end
  name = M.safe_name(name or "window")

  for _, kind in ipairs(kinds) do
    local ok, widget = pcall(function() return mgr:CreateGUIWindow1(kind, name) end)
    if not (ok and widget) then
      ok, widget = pcall(function() return mgr:CreateGUIWindow(kind, name) end)
    end
    if ok and widget then
      made = made + 1
      return widget, kind
    end
  end
  return nil
end

function M.area(widget, x, y, width, height)
  return util.setter(widget, "SetArea", { 0, x }, { 0, y }, { 0, width }, { 0, height })
end

function M.attach(parent, widget)
  if not parent or not widget then return false end
  return util.setter(parent, "AddChildWindow", widget)
end

function M.detach(parent, widget)
  if not parent or not widget then return false end
  if util.setter(parent, "RemoveChildWindow1", widget) then return true end
  if util.setter(parent, "RemoveChildWindow", widget) then return true end
  if util.setter(parent, "RemoveChild", widget) then return true end
  return false
end

function M.top(widget, level)
  if not widget then return end
  util.setter(widget, "SetAlwaysOnTop", true)
  util.setter(widget, "SetLevel", level or 99990)
  util.setter(widget, "SetVisible", true)
end

function M.set_text(widget, text)
  if not widget then return end
  if not util.setter(widget, "SetText", tostring(text)) then
    util.setter(widget, "SetProperty", "Text", tostring(text))
  end
end

function M.set_color(widget, color)
  if not widget or not color then return end
  util.setter(widget, "SetTextColor", color)
end

function M.set_draw_color(widget, color)
  if not widget or not color then return end
  util.setter(widget, "SetDrawColor", color)
end

function M.set_visible(widget, visible)
  if widget then util.setter(widget, "SetVisible", visible and true or false) end
end

function M.is_visible(widget)
  if not widget then return false end
  local ok, visible = pcall(function() return widget:IsVisible() end)
  if ok then return visible and true or false end
  return false
end

function M.set_prop(widget, key, value)
  if widget then util.setter(widget, "SetProperty", key, tostring(value)) end
end

function M.text(parent, label, x, y, width, height, opts)
  opts = opts or {}
  local widget = M.make({ "StaticText", "Text" }, opts.name or M.unique("text"))
  if not widget then return nil end

  M.set_text(widget, label)
  M.set_color(widget, opts.color or { 1, 1, 1, 1 })
  util.setter(widget, "SetTextScale", opts.scale or 1)
  util.setter(widget, "SetTouchable", false)
  M.top(widget, opts.level or 99999)
  M.area(widget, x, y, width, height)
  M.attach(parent, widget)
  return widget
end

-- Image strings differ per game, so callers pass them explicitly. When they
-- don't, we leave the engine's default button skin alone.
function M.apply_image(widget, image)
  if not widget or type(image) ~= "string" or image == "" then return end
  util.setter(widget, "SetNormalImage", image)
  util.setter(widget, "SetPushedImage", image)
  util.setter(widget, "SetProperty", "NormalImage", image)
  util.setter(widget, "SetProperty", "PushedImage", image)
end

function M.on_click(button, fn)
  if not button or type(fn) ~= "function" then return false end

  local last = nil
  local function handler()
    -- Some builds deliver ButtonClick and WindowClick for one tap. The
    -- debounce keeps an action from running twice.
    local now = os.clock()
    if last and now - last < 0.20 then return end
    last = now
    pcall(fn)
  end

  -- A native widget can throw when an unimplemented property is read. Reading
  -- registerEvent is one of those cases on g2033, so every probe is guarded and
  -- subscribe is preferred.
  local function method(name)
    local ok, fn = pcall(function() return button[name] end)
    if ok and type(fn) == "function" then return fn end
    return nil
  end

  local bound = false
  local subscribe = method("subscribe")
  if subscribe and UIEvent then
    local ok = pcall(subscribe, button, UIEvent.EventButtonClick, handler)
    bound = bound or ok
    if UIEvent.EventWindowClick then
      pcall(subscribe, button, UIEvent.EventWindowClick, handler)
    end
  end
  -- Only probe the other binding when subscribe did not work. Reading an
  -- unimplemented method on the native widget logs GET_GLOBAL on g2033.
  if not bound then
    local register = method("registerEvent")
    if register then
      local ok = pcall(register, button, "ButtonClick", handler)
      bound = bound or ok
    end
  end
  return bound
end

function M.button(parent, label, x, y, width, height, on_click, opts)
  opts = opts or {}
  local widget = M.make({ "Button" }, opts.name or M.unique("button"))
  if not widget then return nil end

  M.set_text(widget, label)
  M.set_color(widget, opts.color or { 1, 1, 1, 1 })
  util.setter(widget, "SetTextScale", opts.scale or 1)
  util.setter(widget, "SetTouchable", true)
  M.set_prop(widget, "BackgroundEnabled", "true")
  M.set_prop(widget, "BackgroundColor", opts.background or "0.10 0.13 0.18 0.96")
  M.apply_image(widget, opts.image)
  if opts.draw_color then M.set_draw_color(widget, opts.draw_color) end
  M.top(widget, opts.level or 99995)
  M.area(widget, x, y, width, height)
  M.on_click(widget, on_click)
  M.attach(parent, widget)
  return widget
end

function M.panel(opts)
  opts = opts or {}
  local widget = M.make({ "Frame", "Layout" }, opts.name or M.unique("panel"))
  if not widget then return nil end

  M.set_prop(widget, "FrameEnabled", "true")
  M.set_prop(widget, "BackgroundEnabled", "true")
  M.set_prop(widget, "BackgroundColor", opts.background or "0.03 0.05 0.09 0.94")
  M.top(widget, opts.level or 99990)
  M.area(widget, opts.x or 40, opts.y or 120, opts.width or 420, opts.height or 260)
  M.attach(M.root(), widget)
  return widget
end

function M.created()
  return made
end

return M
