-- A toggle shows up in the default panel automatically and is also bound to
-- key.f6. Replace the body with whatever the game needs.

bglx.toggle("key.f6", "Example toggle", function(on)
  bglx.log("example toggle is now %s", tostring(on))
  bglx.emit("example.toggle", on)
end, { default = false })
