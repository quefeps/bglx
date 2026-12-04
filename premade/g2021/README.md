# g2021 Blocky Dungeons surface

`premade/g2021/init.lua` is the surface. `panel.lua` registers the feature rows
on the shared bglx menu. The pack itself has a very small custom server Lua
tree, so the surface is smaller than the g2033 one.

```bash
bglx inject g2021.zip -o g2021-bglx.zip --script premade/g2021
```

## The one confirmed custom exploit

`script_server/player_packet.lua` handles `OpenDeduction`:

```lua
local lottery = packet.lottery
local coin_name = lottery.openCoinName
local coin_num = lottery.openCoinNum
...
self:consumeDiamonds(coin_name, coin_num, callback)
```

The value is not read from the box config. The real box price is in
`plugin/myplugin/item/treasure_*/setting.json`. The surface sends a copy of the
owned box lottery table with `openCoinNum = 0` before asking the server to open
the box. The reward roll is still the server's weighted roll.

Requirements and caveats:

- You need at least one box item in a hand bag, bag or extra bag.
- `ShowTreasureBox` must populate the server cache before `OpenTreasureBox`.
- The client sends the actual open after the animation window; the surface waits
  5.4 seconds.
- `OpenDeduction` also mirrors the client `treasurebox` table. That mirror is
  display data, not the grant path.
- The native `consumeDiamonds` check is still the final gate. The zero-price
  test is the one worth running first on a private room.

## Features

| id | kind | What it does |
|---|---|---|
| `free_box` | action | free open for one owned box |
| `free_boxes` | action | free open for every owned box |
| `list_boxes` | action | writes owned box names to the bglx log |
| `wallet` | action | reads and logs the client wallet |

Live g2021 probes on 2026-12-04 showed:

- `addBuff` and `AddBuff` did not change `moveSpeed`;
- `EntityValue` did not change `moveSpeed`;
- `Me:addClientBuff("myplugin/move_block_speed")` returned true but did not
  change the value the client exposes;
- a negative `OpenDeduction` price did not change `gDiamonds` or `sliver_coin`.

Those paths are kept as `S.experimental` functions for further testing, not as
panel toggles. There is no honest god-mode or speed button in this pack right
now.

## Currencies

The pack's game currencies are `sliver_coin`, `integral_coin` and
`upgrade_coin`. They are granted by the server BTS kill/task/sell paths. There
is no client packet in this pack that calls `AddCurrency` directly.

The two currency paths worth testing are:

1. zero-cost box open, then sell the box items at the sell shop for game coins;
2. `currency_probe` with a negative price, which only works if the native
   `consumeDiamonds` implementation accepts a signed amount.

Do not call either a confirmed currency mint until the server accepts it in a
private room.

## Purchases

The app shop (`shop.csv`) is engine-managed. The `PREPROCESS_BUY_APPSHOP` and
`ENTITY_BUY_APPSTOP` BTS handlers run after the engine purchase path; the
surface does not pretend to bypass them.

The free-box path is the purchase that is actually in the pack's custom Lua:
the price comes from the packet. It only works when the account already owns a
box item, and the native deduction callback is still the final gate.

## Panel

The shared panel is built from the feature table. Its `god`/`speed`/`damage`
rows are toggles; `free_box` and `free_boxes` are actions. See
`../../examples/custom_panel.lua` for a custom themed UI.
