-- Default bglx panel.
--
-- It lists whatever scripts registered with bglx.toggle()/bglx.action(). The
-- runtime does not ship any game-specific features, so an empty script list
-- gives you a small launcher and an empty panel, not a fake cheat menu.

local M = {}

local X
local state = {
  built = false,
  page = 1,
  page_size = 8,
  panel = nil,
  launcher = nil,
  rows = {},
  page_label = nil,
  prev = nil,
  next = nil,
  footer = nil,
  height = 488,
  width = 440,
}

local COL = {
  text = { 1, 1, 1, 1 },
  title = { 0.35, 0.82, 1, 1 },
  muted = { 0.64, 0.68, 0.74, 1 },
  on = { 0.24, 0.84, 0.46, 1 },
  off = { 0.58, 0.62, 0.68, 1 },
  action = { 0.36, 0.72, 1, 1 },
  bg = "0.035 0.055 0.090 0.94",
}

local function items()
  local out = {}
  for _, item in ipairs(X.toggles) do out[#out + 1] = item end
  for _, item in ipairs(X.actions) do out[#out + 1] = item end
  return out
end

local function key_suffix(item)
  if type(item.key) == "string" and item.key ~= "" then
    return "  (" .. item.key .. ")"
  end
  return ""
end

local function label_for(item)
  if item.kind == "toggle" then
    return string.format("[%s] %s%s", item.value and "ON " or "OFF", item.label, key_suffix(item))
  end
  return "    " .. tostring(item.label) .. key_suffix(item)
end

local function color_for(item)
  if item.kind == "toggle" then
    return item.value and COL.on or COL.off
  end
  return COL.action
end

local function hide_rows()
  for _, row in ipairs(state.rows) do
    if not X.ui.detach(state.panel, row.button) then
      X.ui.set_visible(row.button, false)
    end
  end
  state.rows = {}
end

local function refresh_labels()
  for _, row in ipairs(state.rows) do
    if row.item then
      X.ui.set_text(row.button, label_for(row.item))
      X.ui.set_color(row.button, color_for(row.item))
      X.ui.set_draw_color(row.button, color_for(row.item))
    end
  end
end

local function create_row(item, index)
  local y = 88 + (index - 1) * 44
  local button = X.ui.button(state.panel, label_for(item), 16, y, state.width - 32, 40, function()
    if item.kind == "toggle" then
      item:toggle()
    else
      item:run()
    end
  end, {
    -- unique because the panel can be rebuilt on a registry change
    name = X.ui.unique("row"),
    color = color_for(item),
    draw_color = color_for(item),
    background = "0.07 0.09 0.13 0.92",
    scale = 0.92,
  })
  if button then
    state.rows[#state.rows + 1] = { item = item, button = button }
  end
end

function M.refresh()
  if not state.built then return end

  local all = items()
  local pages = math.max(1, math.ceil(#all / state.page_size))
  if state.page > pages then state.page = pages end
  if state.page < 1 then state.page = 1 end

  hide_rows()

  local first = (state.page - 1) * state.page_size + 1
  local last = math.min(#all, first + state.page_size - 1)
  local row_index = 0
  for index = first, last do
    row_index = row_index + 1
    create_row(all[index], row_index)
  end

  if #all == 0 then
    local empty = X.ui.text(state.panel, "no scripts registered", 20, 100, state.width - 40, 28, {
      name = "bglx_empty",
      color = COL.muted,
      scale = 0.9,
    })
    if empty then state.rows[#state.rows + 1] = { item = nil, button = empty } end
  end

  if state.page_label then
    X.ui.set_text(state.page_label, string.format("%d/%d", state.page, pages))
  end
  if state.prev then X.ui.set_visible(state.prev, state.page > 1) end
  if state.next then X.ui.set_visible(state.next, state.page < pages) end
  if state.footer then
    X.ui.set_text(state.footer, string.format("%d script item(s)  ·  bglx %s", #all, X.version))
  end
end

local function build_window()
  local screen_w = X.ui.size()
  local x = math.max(16, screen_w - state.width - 18)

  state.panel = X.ui.panel({
    name = "bglx_panel",
    x = x,
    y = 92,
    width = state.width,
    height = state.height,
    background = COL.bg,
  })
  if not state.panel then return false end
  X.ui.set_visible(state.panel, false)

  X.ui.text(state.panel, "bglx", 18, 10, 160, 34, {
    name = "bglx_title",
    color = COL.title,
    scale = 1.35,
  })
  X.ui.text(state.panel, "Blockman GO Lua eXecutor", 18, 43, 300, 20, {
    name = "bglx_sub",
    color = COL.muted,
    scale = 0.78,
  })

  local runner = X.ui.button(state.panel, "run", state.width - 102, 10, 44, 32, function()
    if type(X.open_executor) == "function" then X.open_executor() end
  end, {
    name = "bglx_executor_open",
    color = { 0.82, 0.9, 1, 1 },
    background = "0.07 0.09 0.13 0.92",
    scale = 0.8,
  })
  if runner then runner.is_runner = true end

  local close = X.ui.button(state.panel, "x", state.width - 52, 10, 36, 32, function()
    M.close()
  end, {
    name = "bglx_close",
    color = { 1, 0.55, 0.55, 1 },
    background = "0.18 0.07 0.08 0.95",
    scale = 1,
  })
  if close then close.is_close = true end

  state.prev = X.ui.button(state.panel, "<", 16, state.height - 38, 36, 28, function()
    state.page = state.page - 1
    M.refresh()
  end, {
    name = "bglx_prev",
    color = COL.muted,
    background = "0.07 0.09 0.13 0.92",
    scale = 0.9,
  })
  state.next = X.ui.button(state.panel, ">", state.width - 52, state.height - 38, 36, 28, function()
    state.page = state.page + 1
    M.refresh()
  end, {
    name = "bglx_next",
    color = COL.muted,
    background = "0.07 0.09 0.13 0.92",
    scale = 0.9,
  })
  state.page_label = X.ui.text(state.panel, "1/1", state.width / 2 - 24, state.height - 36, 48, 24, {
    name = "bglx_page",
    color = COL.muted,
    scale = 0.8,
  })
  state.footer = X.ui.text(state.panel, "", 16, state.height - 66, state.width - 80, 20, {
    name = "bglx_footer",
    color = COL.muted,
    scale = 0.72,
  })

  state.launcher = X.ui.button(X.ui.root(), "bglx", math.max(16, screen_w - 92), 24, 72, 34, function()
    if X.ui.is_visible(state.panel) then M.close() else M.open() end
  end, {
    name = "bglx_launcher",
    color = COL.title,
    background = "0.05 0.09 0.14 0.95",
    scale = 0.95,
  })

  state.built = true
  return true
end

-- Test/debug helper: the current page's rows, with the widget for each item.
function M.rows()
  local out = {}
  for _, row in ipairs(state.rows) do
    if row.item then out[#out + 1] = { item = row.item, button = row.button } end
  end
  return out
end

function M.open()
  if not state.built then
    if not build_window() then return end
  end
  X.ui.set_visible(state.panel, true)
  X.ui.set_visible(state.launcher, false)
  M.refresh()
end

function M.close()
  if state.panel then X.ui.set_visible(state.panel, false) end
  if state.launcher then X.ui.set_visible(state.launcher, true) end
end

function M.toggle()
  if state.panel and X.ui.is_visible(state.panel) then
    M.close()
  else
    M.open()
  end
end

function M.install(x)
  X = x
  x.menu = M
  x.ui_ready(function()
    if build_window() then
      M.refresh()
      x.events.on("changed", function() M.refresh_labels() end)
      x.events.on("registry", function() M.refresh() end)
    end
  end)
end

return M
