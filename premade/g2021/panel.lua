-- g2021 panel bootstrap.
bglx.ready(function()
  if bglx.g2021 then
    bglx.register_features(bglx.g2021.features)
    bglx.log("g2021 panel features registered: %d", #bglx.g2021.features)
  else
    bglx.error("g2021 surface missing")
  end
end)
