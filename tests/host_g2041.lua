-- Headless host for the g2041 (Anime All Star) UI/timer API.
--
-- This is not a general "fake engine". It mirrors the bits of g2041 that bglx
-- actually uses: GUIWindowManager.instance:CreateGUIWindow1("Frame"/"Text"/
-- "Button"), GUISystem.instance:GetRootWindow(), World.Timer frames (50 ms),
-- Lib.subscribeKeyDownEvent and Me.sendPacket. If g2041 changes one of those
-- shapes, change this file with it.

local M = {}

local clock = 0
local queue = {}
local next_id = 0
local widgets = {}
local keys = {}

local function add_timer(ms, fn)
  next_id = next_id + 1
  local id = next_id
  queue[#queue + 1] = {
    id = id,
    at = clock + math.max(1, ms),
    fn = fn,
  }
  return function()
    for index, timer in ipairs(queue) do
      if timer.id == id then
        table.remove(queue, index)
        return
      end
    end
  end
end

local function widget(kind, name)
  local w = {
    kind = kind,
    name = name,
    text = "",
    visible = true,
    touchable = false,
    level = 0,
    color = nil,
    draw_color = nil,
    props = {},
    children = {},
    handlers = {},
    area = nil,
  }

  function w:SetText(value) self.text = value end
  function w:SetProperty(key, value) self.props[key] = value end
  function w:SetTextColor(value) self.color = value end
  function w:SetDrawColor(value) self.draw_color = value end
  function w:SetTextScale(value) self.scale = value end
  function w:SetTouchable(value) self.touchable = value end
  function w:SetAlwaysOnTop(value) self.top = value end
  function w:SetLevel(value) self.level = value end
  function w:SetVisible(value) self.visible = value and true or false end
  function w:IsVisible() return self.visible end
  function w:SetArea(x, y, width, height) self.area = { x, y, width, height } end
  function w:AddChildWindow(child)
    self.children[#self.children + 1] = child
    child.parent = self
  end
  function w:GetPixelSize() return { x = 1280, y = 720 } end
  function w:SetNormalImage(value) self.normal_image = value end
  function w:SetPushedImage(value) self.pushed_image = value end

  local function bind(widget, event, fn)
    local list = widget.handlers[event]
    if not list then
      list = {}
      widget.handlers[event] = list
    end
    list[#list + 1] = fn
  end
  function w:subscribe(event, fn) bind(self, event, fn) end
  function w:registerEvent(event, fn) bind(self, event, fn) end

  widgets[name] = w
  return w
end

function M.install(opts)
  opts = opts or {}
  clock = 0
  queue = {}
  widgets = {}
  keys = {}
  M.sent = {}
  M.lib_logs = 0
  M.widgets_named = widgets

  _G.T = function(tbl, key) return tbl[key] end

  _G.World = {
    isClient = true,
    CurWorld = {},
    Timer = function(frames, fn)
      return add_timer(math.max(1, frames) * 50, fn)
    end,
    LightTimer = function(_key, frames, fn)
      return add_timer(math.max(1, frames) * 50, fn)
    end,
  }

  local game_root = opts.game_root or "."
  _G.Root = {
    Instance = function()
      return {
        getGamePath = function() return game_root .. "/" end,
      }
    end,
  }
  _G.loadLua = function(name, search)
    local path = package.searchpath(name, search)
    if not path then return nil end
    local file = io.open(path, "rb")
    if not file then return nil end
    local data = file:read("*a")
    file:close()
    return path, data
  end

  _G.UIEvent = {
    EventButtonClick = "ButtonClick",
    EventWindowClick = "WindowClick",
  }

  local root = widget("Root", "root")
  _G.GUISystem = {
    instance = {
      GetRootWindow = function() return root end,
    },
  }

  -- g2041 uses Frame/Text/Button. Layout/StaticText are g2038 names; returning
  -- nil for them makes the fallback path in ui.lua get exercised too.
  local supported = { Frame = true, Text = true, Button = true, StaticImage = true }
  _G.GUIWindowManager = {
    instance = {
      CreateGUIWindow1 = function(_, kind, name)
        if not supported[kind] then return nil end
        return widget(kind, name)
      end,
      CreateGUIWindow = function(_, kind, name)
        if not supported[kind] then return nil end
        return widget(kind, name)
      end,
    },
  }

  _G.Player = {}
  function Player:sendPacket(packet, _resp)
    M.sent[#M.sent + 1] = packet
    return true
  end

  M.values = {
    curHp = 100,
    maxHp = 100,
    atk = 10,
    speed = 1,
    moveSpeed = 0.2,
    hurtSub = 1,
  }
  M.fly_mode = 0
  M.props = {}

  _G.BigInteger = {
    Create = function(value)
      return { IsBigInteger = true, value = value }
    end,
    Recover = function(value)
      if type(value) == "table" then return value.value end
      return value
    end,
  }

  local function entity(objID, name, isMain)
    local e = {
      objID = objID,
      name = name,
      isPlayer = true,
      isMainPlayer = isMain or false,
    }
    function e:isValid() return true end
    function e:getCfgName() return "myplugin/player1" end
    function e:getPosition() return { x = 1, y = 2, z = 3 } end
    function e:getCurHp() return M.values.curHp end
    function e:getMaxHp() return M.values.maxHp end
    return e
  end

  _G.Me = entity(100, "Tester", true)
  setmetatable(Me, { __index = Player })
  Me.data = function() return {} end
  Me.map = { name = "map001" }
  function Me:getValue(key) return M.values[key] or 0 end
  function Me:setValue(key, value) M.values[key] = value end
  function Me:setFlyMode(value) M.fly_mode = value end
  function Me:setEntityProp(key, value) M.props[key] = value end

  _G.World.CurWorld = {
    getAllEntity = function()
      return { Me, entity(200, "Other", false) }
    end,
  }

  local event_handlers = {}
  _G.Event = {
    EVENT_RANK_INFO_UPDATE = "EVENT_RANK_INFO_UPDATE",
  }

  _G.Lib = {
    log = function(_line) M.lib_logs = M.lib_logs + 1 end,
    subscribeKeyDownEvent = function(key, fn)
      local list = keys[key]
      if not list then
        list = {}
        keys[key] = list
      end
      list[#list + 1] = fn
    end,
    subscribeEvent = function(name, fn)
      local list = event_handlers[name]
      if not list then
        list = {}
        event_handlers[name] = list
      end
      list[#list + 1] = fn
      return function()
        for index, current in ipairs(list) do
          if current == fn then
            table.remove(list, index)
            return
          end
        end
      end, #list
    end,
    emitEvent = function(name, ...)
      for _, fn in ipairs(event_handlers[name] or {}) do
        pcall(fn, ...)
      end
    end,
  }

  if opts.strict then
    -- engine2's common/preload.lua does this. Anything that declares a new
    -- global has to use rawset (or Lib.declare).
    setmetatable(_G, {
      __index = function(_, name)
        error('GET_GLOBAL!!! ' .. tostring(name), 2)
      end,
      __newindex = function(_, name)
        error('SET_GLOBAL!!! ' .. tostring(name), 2)
      end,
    })
  end

  return M
end

function M.press(key)
  local list = keys[key]
  if not list then return end
  for _, fn in ipairs(list) do pcall(fn) end
end

local function click_widget(w)
  if not w then return false end
  -- Buttons get both ButtonClick and WindowClick in engine2. Match that, but
  -- let the loader's own debounce suppress the duplicate.
  for _, event in ipairs({ "ButtonClick", "WindowClick" }) do
    for _, fn in ipairs(w.handlers[event] or {}) do pcall(fn) end
  end
  return true
end

function M.click(name)
  return click_widget(widgets[name])
end

function M.click_widget(w)
  return click_widget(w)
end

function M.advance(ms)
  local target = clock + (ms or 0)
  local guard = 0
  while true do
    local best_index, best_at
    for index, timer in ipairs(queue) do
      if timer.at <= target and (best_at == nil or timer.at < best_at) then
        best_index, best_at = index, timer.at
      end
    end
    if not best_index then break end
    local timer = table.remove(queue, best_index)
    clock = timer.at
    pcall(timer.fn)
    guard = guard + 1
    if guard > 100000 then error("mock timer loop") end
  end
  clock = target
end

function M.now()
  return clock
end

function M.pending()
  return #queue
end

function M.widget(name)
  return widgets[name]
end

return M
