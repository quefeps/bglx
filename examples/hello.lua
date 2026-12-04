-- Smallest useful script: wait for the game, then write one line to the bglx
-- log buffer. Nothing is printed unless --verbose was used.

bglx.ready(function()
  bglx.log("hello from %s on %s", bglx.version, bglx.game)
end)
