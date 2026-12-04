-- Copy this folder to premade/<game>/ and rename the labels.
-- The core does not read this folder unless you pass it to bglx inject.

bglx.ready(function()
  bglx.log("template loaded on %s", bglx.game)
end)

bglx.toggle("key.f1", "Template toggle", function(on)
  bglx.log("template toggle is %s", tostring(on))
end, { default = false })

bglx.action("key.f2", "Template action", function()
  bglx.log("template action")
end)
