-- Optional file runner panel.
--
-- The surface can stay UI free; this module is for the developer who wants a
-- quick list of bglx/scripts/*.lua and a run button. Open it from a script:
--
--   bglx.open_executor()
--
-- or require it directly with the normal module path.

local UI = require("client.bglx.ui")
local external = require("client.bglx.external")

local M = {}

local state = {
  panel = nil,
  rows = {},
  title = nil,
  empty = nil,
}

local function clear_rows()
  for _, row in ipairs(state.rows) do
    if not UI.detach(state.panel, row) then UI.set_visible(row, false) end
  end
  state.rows = {}
  if state.empty then
    if not UI.detach(state.panel, state.empty) then UI.set_visible(state.empty, false) end
    state.empty = nil
  end
end

function M.refresh()
  if not state.panel then return end
  clear_rows()
  local names = external.list()
  local width = 420
  if #names == 0 then
    state.empty = UI.text(state.panel, "no scripts in " .. tostring(external.scripts_dir() or "?"),
      16, 88, width - 32, 40, { name = "bglx_exec_empty", color = { 0.65, 0.7, 0.75, 1 }, scale = 0.78 })
    return
  end
  local limit = math.min(#names, 8)
  for index = 1, limit do
    local name = names[index]
    local button = UI.button(state.panel, name, 16, 84 + (index - 1) * 40, width - 32, 34, function()
      local result, err = external.run(name, bglx)
      if err then
        bglx.error("executor %s: %s", name, tostring(err))
        bglx.emit("executor.error", name, err)
      else
        bglx.log("executor ran %s", name)
        bglx.emit("executor.ran", name, result)
      end
    end, {
      name = UI.unique("exec_row"),
      color = { 0.82, 0.9, 1, 1 },
      background = "0.07 0.09 0.13 0.92",
      scale = 0.82,
    })
    if button then state.rows[#state.rows + 1] = button end
  end
  if #names > limit then
    state.empty = UI.text(state.panel, string.format("and %d more in the scripts folder", #names - limit),
      16, 84 + limit * 40, 388, 22, {
        name = "bglx_exec_more",
        color = { 0.64, 0.68, 0.74, 1 },
        scale = 0.74,
      })
  end
end

function M.open()
  if state.panel then
    UI.set_visible(state.panel, true)
    M.refresh()
    return state.panel
  end

  state.panel = UI.panel({
    name = "bglx_executor",
    x = 32,
    y = 96,
    width = 420,
    height = 520,
    background = "0.035 0.055 0.09 0.96",
  })
  if not state.panel then return nil end

  UI.text(state.panel, "bglx scripts", 16, 10, 300, 30, {
    name = "bglx_exec_title",
    color = { 0.35, 0.82, 1, 1 },
    scale = 1.25,
  })
  UI.text(state.panel, external.scripts_dir() or "game dir unavailable", 16, 44, 388, 18, {
    name = "bglx_exec_path",
    color = { 0.64, 0.68, 0.74, 1 },
    scale = 0.72,
  })

  UI.button(state.panel, "reload all", 16, 468, 180, 36, function()
    bglx.reload_external()
    M.refresh()
  end, {
    name = "bglx_exec_reload",
    color = { 0.35, 0.82, 1, 1 },
    background = "0.07 0.09 0.13 0.92",
    scale = 0.85,
  })

  UI.button(state.panel, "close", 204, 468, 200, 36, function()
    M.close()
  end, {
    name = "bglx_exec_close",
    color = { 0.82, 0.84, 0.88, 1 },
    background = "0.07 0.09 0.13 0.92",
    scale = 0.85,
  })

  M.refresh()
  return state.panel
end

function M.close()
  if state.panel then UI.set_visible(state.panel, false) end
end

return M
