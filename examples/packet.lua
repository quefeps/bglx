-- Packet tap. The wrapper is installed only while this listener is alive, so a
-- package with no packet scripts never touches Me.sendPacket.

local tap = bglx.on_send(function(packet)
  if type(packet) == "table" and packet.pid then
    bglx.debug("outgoing %s", tostring(packet.pid))
  end
end)

-- Keep a reference so the listener is not collected if you want it for the
-- whole session. Call tap.off() to put Me.sendPacket back. engine2 uses a
-- strict _G, so rawset is the only way to add a new global from a script.
rawset(_G, "example_packet_tap", tap)
