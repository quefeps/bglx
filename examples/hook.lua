-- Hook one method, then put it back. bglx.hook() returns a handle and never
-- assumes the method exists: on a build without sendPacket it returns nil.

bglx.ready(function()
  local me = bglx.player()
  if not me then return end

  local hook = bglx.hook(me, "sendPacket", function(original, self, packet)
    return original(self, packet)
  end)

  if hook then
    bglx.after(10000, function() hook.restore() end)
  end
end)
