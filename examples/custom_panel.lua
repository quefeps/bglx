-- A custom panel. Replace the colors and optional image strings with the look
-- you want; the layout helpers stay the same.
bglx.ui_ready(function()
  local ui = bglx.ui
  ui.set_theme({
    panel_background = "0.04 0.06 0.10 0.96",
    button_background = "0.10 0.16 0.22 0.96",
    title = { 1, 0.72, 0.32, 1 },
    on = { 0.35, 0.95, 0.55, 1 },
  })

  local width, height = 360, 300
  local x, y = 24, 120
  local panel = ui.panel({
    name = "example_panel",
    x = x,
    y = y,
    width = width,
    height = height,
    background = ui.theme.panel_background,
  })
  if not panel then return end

  ui.text(panel, "MY UI", 18, 10, 180, 32, {
    color = ui.theme.title,
    scale = ui.theme.title_scale,
  })
  ui.text(panel, "drop your own image and buttons here", 18, 44, 320, 20, {
    color = ui.theme.muted,
    scale = 0.78,
  })

  local state = false
  local button
  button = ui.button(panel, "TOGGLE", 18, 84, width - 36, 44, function()
    state = not state
    ui.set_text(button, (state and "[ON] " or "[OFF] ") .. "My toggle")
    ui.set_color(button, state and ui.theme.on or ui.theme.off)
  end, {
    color = ui.theme.off,
    background = ui.theme.button_background,
  })

  local close = ui.button(panel, "x", width - 46, 10, 30, 30, function()
    ui.set_visible(panel, false)
  end, {
    color = { 1, 0.55, 0.55, 1 },
    background = "0.18 0.07 0.08 0.95",
  })

  -- optional image: use an asset string that exists in your game
  -- ui.image(panel, "set:new_gui_material.json image:player_list_bg", 18, 140, 120, 60)

  -- Drag by the panel background. The callback gets cumulative pixels.
  local base
  ui.drag(panel, function(dx, dy, active)
    if active and not base then base = { x = x, y = y } end
    if base then
      x, y = base.x + dx, base.y + dy
      ui.area(panel, x, y, width, height)
    end
  end, function()
    base = nil
  end)
end)
