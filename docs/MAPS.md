# Map styles: harness results

Generated 2026-11-30 by the PM bot with `./tools/playtest.sh --map <style> --seeds 6 --minutes 45` (AI-vs-AI, Normal), on main + #186.

| style | avg length | avg battles | captures | attacker / defender wins | winners | raids |
| --- | --- | --- | --- | --- | --- | --- |
| classic | 39.1 min | 5.5 | 6 | 15 / 18 | baron 3, merchant 2, warlord 1 | 44 |
| riverlands | 41.5 min | 5.8 | 3 | 21 / 14 | baron 2, warlord 2, merchant 1, player 1 | 46 |
| highlands | 44.7 min | 11.2 | 3 | 38 / 29 | warlord 2, baron 2, merchant 1, player 1 | 39 |
| crossroads | 43.3 min | 5.7 | 3 | 18 / 16 | baron 3, warlord 1, merchant 1, player 1 | 47 |

Notes: every style finished all 6 matches with winners spread across lords. Highlands roughly doubles battle count (narrow passes force contact) — worth watching for fatigue. Classic is the only style where captures are frequent.

## Classic remodel (#190)

Ran Godot 4.7.2 on seeds 1000–1011 with all four lords controlled by AI, Normal difficulty and a 45-minute limit. The before run used `f6bc87b` with the same counters added to the original layout. Both runs used `./tools/playtest.sh --map classic --seeds 12 --minutes 45 --seed-base 1000`. Matches stop when a lord wins.

| Metric | Original Classic | Remodeled Classic |
| --- | ---: | ---: |
| Matches finished | 12 | 12 |
| Average match length | 40.1 min | 41.0 min |
| Battles (attacker / defender wins) | 62 (33 / 29) | 61 (31 / 30) |
| Captures | 10 | 7 |
| Raids launched | 90 | 96 |
| Army march orders | 215 | 220 |
| Offensive legs, including bandits | 133 | 145 |
| Raid legs, including bandits | 112 | 121 |
| Distinct offensive routes | 9 | 10 |
| Busiest offensive route | 25 / 133 (18.8%) | 25 / 145 (17.2%) |
| Busiest individual road edge | 57 / 133 (42.9%) | 39 / 145 (26.9%) |
| Battles at fort / ford / pass / bridge | 0 / 0 / 0 / 0 | 0 / 1 / 3 / 5 |
| Winners (Ashford / Greywatch / Redmoor / Goldhaven) | 0 / 4 / 5 / 3 | 2 / 2 / 3 / 5 |

| Route types per offensive leg | Original Classic | Remodeled Classic |
| --- | ---: | ---: |
| Main road | 133 | 129 |
| Bridge | 35 | 68 |
| Ford | 0 | 16 |
| Pass | 0 | 55 |
| Forest track | 0 | 39 |

The counters use the path assigned when an offensive leg begins, including subsequent legs of multi-town raids. Both directions count as the same route. Each leg counts once per type present on its path, so the type counts can overlap. The busiest edge moved from Redmoor's eastern fort approach (`warlord|wp_ne`) to Redstone Junction's link to the Exchange road (`east_north|wp_e`). The busiest full route stayed below the 50% target. The new shortest route between Ashford and Redmoor went inland through Ashwood Track, King's Crossroads and Redmoor Pass on 23 offensive legs.
