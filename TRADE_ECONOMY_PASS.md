# Trade & Economy Playtest Pass

Branch: `deepseek/trade-economy-pass` (from `main` `c01dde1`). No commits, no push.

> **Later pass:** the numbers below are the #119 trade/economy baseline. A follow-up on
> `deepseek/scale-numbers-10x` divided every resource amount by ~10 (start 50 each / 20 gold,
> 1/5/50 trade steps, lot size 1 at L1). Current values: section 4 below and GDD 18.5.

## 1) Early economy pacing
Kept the GDD formulas (field output = base x growth^level, cost = base x cost_growth^level,
build time = base x time_growth^level / (1 + 0.1 x Town Hall), 8 outer fields + workshops,
50/50 rule, Town Hall caps) and only retuned the values.

| Value | Before | After |
| --- | --- | --- |
| Start wood / stone / iron / grain | 300 each | **500 each** |
| Start gold | 100 | **200** |
| `field_base_per_min` | 10.0 | **16.0** |
| `cost_growth` / `field_growth` | 1.6 / 1.35 | unchanged |
| `build_time_base_s` | 20.0 | **12.0** |
| Town Hall base | 120/120/80/60 | **84/84/56/42** |
| Houses base | 80/50/20/40 | **56/35/14/28** |
| Warehouse base | 90/90/40/20 | **63/63/28/14** |
| Granary base | 90/60/30/20 | **63/42/21/14** |
| Market base | 100/80/50/80 | **60/45/30/40** |
| Woodcutter base | 40/60/50/30 | **28/42/35/21** |
| Quarry base | 60/30/50/30 | **42/21/35/21** |
| Iron Mine base | 70/60/30/30 | **49/42/21/21** |
| Farm base | 60/60/50/15 | **42/42/35/11** |

Start buildings and units are unchanged. The first field upgrade at Town Hall 1 is now 16.4 s
(before 27.3 s) and every starting resource runs at 32/min (before 20/min). The Market is
buildable at Town Hall 1 (the TH2 requirement is gone).

## 2) Merchant / Exchange rates
| Value | Before | After |
| --- | --- | --- |
| Market swap | 3:1 | **2:1** |
| Market L5 swap | 2:1 | **3:2 (1.5:1)** |
| Exchange spread | 0.10 | **0.05** |
| Exchange instant fee | 0.10 | **0.00** |
| Buy / sell price | mid x 1.05 x 1.10 / mid x 0.95 x 0.90 | **mid x 1.025 / mid x 0.975** |

`Exchange.buy`, `Trade.swap`, `Trade.execute` and `Game.gift` no longer clamp goods away:
buy/gift send only what fits, swap/execute reject the deal when the received side would overflow.

## 3) Trade board (new primary player trade system)
- `Place Trade` (K) is visible from the start in the command grid and the Trade tab; no Market
  needed. Trader level = `max(1, Market level)`.
- Right-side panel: `I'll give` / `Give me` resource pickers, 5/50/500 step buttons, a ratio
  selector (1:1, 2:1, 1:2, 3:1, 1:3, 3:2, 2:3) and a `Place Trade` button. Esc closes it.
- Lot size = trader level + 1 (L1 = 2 ... L5 = 6), applied to both sides of the ratio. A L1
  trader offering 12 wood for 12 gold sells six 2-wood-for-2-gold lots. Offers are rounded to
  whole lots when placed.
- Trader steps/max give side: L1 5/50, L2 5,50/200, L3+ 5,50,500/500, L4/1000, L5/2000.
- The give side is **escrowed** on posting; cancelling refunds unsold lots. One click buys one
  lot; a click on your own offer withdraws it. A lot that would overflow the buyer's or seller's
  store is rejected and nothing is charged.
- AI rivals post fair-ish surplus-for-deficit offers on their loop and buy player lots. Player
  and AI offers share one `Game.trade_offers` list and the right-edge strip.
- Offer strip: per-lot get/pay pair, ratio, seller trader level, lots left; a scale bounce,
  flying resource icons to the top-bar chips, a procedural `Sfx.trade()` chime, a lot-counter
  tick and a fade-out when sold out. Own offers show `Yours` and can be withdrawn.
- The old AI Accept/Decline offer popup is retired; `scripts/ui/offer_popup.gd` was removed.

## Files
- Data: `data/resources.json`, `data/economy.json` (was `buildings.json` before Phase E1), `data/ai.json`.
- Sim: `scripts/sim/trade_board.gd` (new), `game_state.gd`, `trade.gd`, `exchange.gd`.
- AI: `scripts/ai/ai_controller.gd`.
- UI: `scripts/ui/place_trade_panel.gd` (new), `trade_strip.gd` (new), `match_ui.gd`,
  `sub_modal.gd`, `diplomacy_panel.gd`, `action_catalog.gd`, `ui_theme.gd`, `sfx.gd`,
  `how_to_play.gd`, `info_text.gd`, `tutorial.gd`, `main.gd`.
- Docs: `docs/GDD.md` (sections 2, 3, 7, 9, 12, 15 and new section 18 with the full
  before/after tables), `docs/PHASE_C_ADDENDUM.md`, `docs/REDESIGN_ARMIES_UI.md`.
- Tests: new `tests/test_trade_board.gd` (10 tests) plus strip/panel UI tests; updated economy/building/trade/UI tests.

## Tests
`./tools/run_tests.sh` (with a writable `XDG_DATA_HOME` because this sandbox's `$HOME` is
read-only): **239 tests, 2079 asserts, all passed**. No new failures; the 2 baseline failures
seen without a writable user dir are environmental and were already present on `main`.


## 4) 10x numeric rescale (branch `deepseek/scale-numbers-10x`)
The playtest after #119 said the whole numeric system felt about 10x too high. Every positive
resource amount was divided by ~10 and rounded (min 1; upkeep/rates stay floats). Times,
growth multipliers, combat stats, population/army caps, swap ratios, spreads, fees, difficulty
multipliers, raid shares and the 50/50 rule did not scale. The full per-number table is in
**GDD 18.5**; the headline values are:

| Value | #119 | After 10x rescale |
| --- | --- | --- |
| Start wood / stone / iron / grain | 500 each | **50 each** |
| Start gold | 200 | **20** |
| `field_base_per_min` | 16.0 | **1.6** |
| `storage_base` (L1 cap) | 800.0 (1120) | **80.0 (112)** |
| `gold_per_10_pop_per_min` | 1.0 | **0.1** |
| Town Hall base cost | 84/84/56/42 | **8/8/6/4** |
| Footman cost / upkeep / carry | 40/20/30/10, 1, 40 | **4/2/3/1, 0.1, 4** |
| Market / `trade.merchant_carry` | 500 | **50** |
| Board steps (L1 / L2 / L3+) | 5 / 5,50 / 5,50,500 | **1 / 1,5 / 1,5,50** |
| Board max offer (L1–L5) | 50/200/500/1000/2000 | **5/20/50/100/200** |
| Board lot size | trader level + 1 (L1 = 2) | **trader level (L1 = 1)** |
| `exchange_reference_stock` | 20000 | **2000** |
| Alliance cost / gift per point | 100 gold / 50 | **10 gold / 5** |
| AI grain upgrade / train threshold | 1.0 / 3.0 | **0.1 / 0.3** |
| AI batch size divisor | 2.0 | **0.2** |

Place Trade now reads its step buttons from the trade config (1/5/50) instead of hardcoding
5/50/500. GDD 18.1–18.4 stay as the history of the #119 pass.
