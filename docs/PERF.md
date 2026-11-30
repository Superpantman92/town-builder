# Web rendering benchmark

The late-game stress scene loads five Town Hall 3 / Wall 3 towns with town life enabled, ten armies, and three concurrent battles. A 300-soldier siege and two 120-soldier road battles start together while the other five armies march. The towns also include working chimneys, two construction sites, and two burned plots.

## Reproduce

- Export with `./tools/export_web.sh` and serve `build/web` over HTTP. Open `/?stress=late&frames=30` for the strategic view. Add `&view=close` to frame the siege. Use `&quality=low`, `medium`, or `high` to fix the preset for the run. Use `&scale=1` with a preset to compare at native 3D resolution. Use `&auto=1` without a fixed preset to exercise the web quality sampler in a fresh browser profile.
- On desktop, run `godot -- --stress-late --stress-frames=30`. Add `--stress-close` for the siege view and `--stress-quality=low|medium|high` to fix the preset and `--stress-scale=1` for native resolution. `--stress-seconds=N` runs the live workload for a set duration. The original single-siege fixture remains available with `--stress` or `?stress=1`.
- Fixed-frame runs warm up for 30 frames and advance the game by 1/12 s each frame. They keep the configured graphics preset unless the web sampler is explicitly enabled. The console summary averages wall-clock frame time and rendering draw calls over the sampled frames. Node and object counts use Godot's global performance monitors. The object count includes resources as well as nodes. [Godot RenderingServer reference](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html)

## Original rendering pass

The baseline is commit `8afe1cc`, which adds the same stress workload to the original renderer. High retains the baseline 4× MSAA and four sun shadow splits, with a shortened shadow range at strategic zoom.

Measurements use the single-threaded GL Compatibility export in Chromium 158 at 1280 × 720, with ANGLE on Mesa llvmpipe (two AMD EPYC 7763 runner vCPUs). This is software rendering. Meeting a frame-rate target on a GPU-equipped midrange laptop still needs hardware measurement.

| Strategic view, 30 measured frames | Frame time (ms) | Draw calls | Nodes | Objects |
| --- | ---: | ---: | ---: | ---: |
| Baseline at 4× MSAA | 2469.90 | 1380.2 | 3463.1 | 8750.8 |
| Optimized High | 2424.40 | 546.7 | 2457.1 | 7515.8 |
| Optimized Low (automatic) | 259.47 | 544.7 | 2457.1 | 7515.8 |
| Reduction at High | 1.8% | 60.4% | 29.0% | 14.1% |

The fresh-profile run with `&auto=1` selected Low during warm-up. At strategic zoom, the large frame-time difference between presets coincided with disabling MSAA and sun shadows.

The renderer batches marching formations, repeated wall models and outskirts dashes, caches battle soldier groups, and culls or throttles distant animation and FX. At close zoom, the renderer draws the detailed models, formations and combat poses.

## Presentation pass 2 re-check

The comparison starts at `0840651`, which includes the combat VFX and atmosphere. Both builds used the single-threaded Godot 4.7.2 GL Compatibility export, Chromium 158 at 1280 × 720, and ANGLE on Mesa llvmpipe on a four-vCPU AMD EPYC 7763 runner. All measurements use 30 warm-up frames and 30 measured frames with the same seeded late-game workload. This is a software-rendered comparison. Frame-rate targets still require a GPU-equipped machine.

| View and preset | Mean frame time (ms) | Draw calls | Nodes | Objects |
| --- | ---: | ---: | ---: | ---: |
| Strategic Low | 279.13 → 288.90 | 653.7 → 665.2 | 3236.1 → 3306.1 | 9416.9 → 9550.9 |
| Strategic Medium | 1376.43 → 1032.47 | 654.7 → 665.2 | 3278.1 → 3348.1 | 9487.9 → 9621.9 |
| Strategic High | 1418.70 → 1111.93 | 655.7 → 666.2 | 3371.1 → 3441.1 | 9651.9 → 9785.9 |
| Siege Low | 284.23 → 216.10 | 314.7 → 326.2 | 3272.1 → 3342.1 | 9547.4 → 9681.4 |
| Siege Medium | 1057.27 → 1058.53 | 395.7 → 408.2 | 3314.1 → 3384.1 | 9618.4 → 9752.4 |
| Siege High (repeat) | 1120.60 → 1104.43 | 650.7 → 663.2 | 3407.1 → 3480.1 | 9782.4 → 9922.4 |

At strategic zoom, Medium skips sun shadows and High uses a single orthogonal shadow map. The measured strategic frame times dropped by 25.0% on Medium and 21.6% on High. Low already skipped shadows. Its strategic sample took 3.5% longer and drew about 12 additional calls with the revised HUD. The Low siege sample took 24.0% less time. Medium siege time was effectively flat. High siege kept four shadow splits. The first sample took 1351.73 ms with other validation running on the host. The repeat was within 1.5% of the baseline, so the samples do not establish a High siege speedup.

Close battle poses update at up to 16 Hz on Low, 24 Hz on Medium, and every frame on High. Distant poses update at 8, 10, and 12 Hz respectively. The renderer budgets two, four, or six impact bursts per effect per frame. Casualty figures allocate on first use within the preset cap. Empty particle batches skip redraws, while off-camera fires and chimneys stop emitting until they re-enter view.

## Classic remodel re-check (#190)

Both builds used the single-threaded Godot 4.7.2 GL Compatibility export with Chromium 158 at 1280 × 720 and ANGLE on Mesa llvmpipe. The baseline was `f6bc87b`. Crown scoring was disabled in both late-game fixtures so the boosted towns could run the full match workload without triggering an immediate victory. Each build started with five towns, ten armies, three battles and 540 soldiers and advanced the match clock to about 5.1 s.

| Strategic Low, 30 measured frames | Mean frame time (ms) | Draw calls | Nodes | Objects |
| --- | ---: | ---: | ---: | ---: |
| Original Classic | 257.80 | 671.3 | 3291.1 | 9565.6 |
| Remodeled Classic | 278.33 | 708.3 | 3279.1 | 9569.9 |

Classic bakes its roads, bridge and ford geometry, and fixed props into static meshes. Pines, broadleaves, and rocks use six MultiMesh batches. The remodeled view used about 8% more frame time and 5.5% more draw calls in this software-rendered sample. GPU hardware frame rates were not measured.

## Classic scenery and graphics settings (#198)

The before and after builds ran on the same four-vCPU Intel Xeon 6975P-C runner, using the single-threaded Godot 4.7.2 GL Compatibility export in Chromium 158 at 1280 × 720. ANGLE used Mesa 26.0.8 llvmpipe. The workload used five towns, ten armies, three battles and 540 soldiers, with 30 warm-up frames and 30 measured frames. The match clock reached about 5.1 s in each run.

| Strategic Low | 3D scale | Mean frame time (ms) | Draw calls | Nodes | Objects |
| --- | ---: | ---: | ---: | ---: | ---: |
| Remodeled Classic, `48ab25b` | 100% | 194.07 | 708.3 | 3492.1 | 10105.9 |
| Scenery pass, same resolution | 100% | 182.63 | 706.3 | 3478.1 | 10092.9 |
| Scenery pass, Low default | 80% | 177.77 | 706.3 | 3478.1 | 10092.9 |
| Fresh profile, Auto selected Low | 80% | 175.37 | 706.3 | 3608.1 | 10312.9 |

At equal resolution, mean frame time fell by 5.9%. The Low default cut 8.4% and finished below the original 257.80 ms Classic result. Compare the rows above to isolate the improvement on the current runner. The earlier checks used a different host.

Spatial batches let the renderer cull foliage in groups. Low uses simple crowns throughout the map, while Medium and High use the full tree models near the camera. Roadside props and rocks disappear at strategic distance, scenery stops casting shadows, and distant town-life updates cap at 4 Hz. Auto selected Low during stress warm-up and retained some pools created with the initial High tier. A separate fresh profile also selected and saved Low on the title screen before any match started.

## Live-build presentation (#205)

Chromium 158 ran the Godot 4.7.2 single-threaded web export at 1280 × 720 with ANGLE on Mesa 26.0.8 llvmpipe, using four AMD EPYC 9V74 runner vCPUs. Each run used its preset’s default render scale and 30 warm-up frames followed by 30 sampled frames. The fixed workload started five towns, ten armies and three battles with 540 soldiers, and it reached about 5.1 seconds of simulation time. The reference build was `b1ad2eb`.

| View and build | Mean frame time (ms) | Draw calls | Nodes | Objects |
| --- | ---: | ---: | ---: | ---: |
| Strategic Low, reference | 255.30 | 707.3 | 3494.1 | 10140.9 |
| Strategic Low, before batching empty plot pads | 261.20 | 694.2 | 3485.1 | 10185.9 |
| Strategic Low, final | 260.50 | 672.3 | 3442.1 | 10100.9 |
| Strategic Low, repeat | 259.67 | 672.3 | 3442.1 | 10100.6 |
| Siege Low, reference | 214.40 | 360.2 | 3530.1 | 10274.7 |
| Siege Low, final | 211.20 | 360.2 | 3478.1 | 10234.7 |
| Strategic Medium, reference | 936.50 | 714.2 | 3536.1 | 10211.6 |
| Strategic Medium, presentation pass | 843.70 | 705.3 | 3568.1 | 10319.0 |
| Strategic High, reference | 1184.47 | 717.3 | 3629.1 | 10376.0 |
| Strategic High, presentation pass | 1137.00 | 707.8 | 3661.1 | 10483.0 |
| Siege Medium, presentation pass | 795.47 | 436.3 | 3605.1 | 10455.7 |
| Siege High, presentation pass | 1025.97 | 651.3 | 3698.1 | 10619.5 |

The final Strategic Low samples used 5.0% fewer draw calls and took 1.7–2.0% more wall-clock time than the reference. Siege Low took 1.5% less time at the same draw count. The Medium and High samples preceded the empty-plot batching change. Medium and High add depth haze, ground texture, animated water and local plot detail. High enables bloom inside 135 m. Low keeps its flat terrain materials and skips the new post effects and marching dust. The renderer now reserves space for higher-priority names before drawing terrain icons, bakes scaffolding into up to two meshes per site, and batches empty plot pads by town. These timings measure the software renderer. Laptop GPU timing remains unmeasured.

## Late-game spectacle (#207)

Use `/?stress=late&frames=30&quality=low&spectacle=famine` to add a completed Royal Citadel, a Grand Market Hall scaffold, a half-built Great Cathedral, the Marshal crest and famine. Substitute `invasion`, `revolt` or `succession` to preview a different crisis. The desktop equivalent is `-- --stress-late --stress-frames=30 --stress-quality=low --stress-spectacle=famine`.

The strategic samples ran in Chromium 158 at 1280 × 720 with WebGL 2 and ANGLE SwiftShader on a four-vCPU AMD EPYC 7763 runner. Each sample used the single-threaded GL Compatibility export, the Low preset at 80% 3D resolution, 30 warm-up frames and 30 measured frames. The three runs advanced five towns, ten armies and three battles to about 5.1 s. Frame times varied across the software-rendered runs. The draw counts show the change in rendering work independently of timing variance.

| Strategic Low | Mean frame time (ms) | Draw calls | Nodes | Objects |
| --- | ---: | ---: | ---: | ---: |
| Presentation baseline, `1fd0151` | 785.10 | 673.2 | 3496.4 | 10241.4 |
| Spectacle build, standard workload | 629.50 | 673.7 | 3507.1 | 10273.9 |
| Spectacle build, wonders and famine | 668.67 | 687.7 | 3531.4 | 10339.2 |

The added scenario drew 14 more calls per frame than the standard workload on the same build, including the crisis HUD. The wonder completion effect ended during warm-up. A separate close siege run with revolt rendered the town fires and crowd alongside the three existing battles and an additional rebel army.

Each wonder uses one baked surface per stage at either distance. A host town reuses its display as its project advances. The close and silhouette meshes switch at 135 m, and one light shaft serves the completion queue. Town ground tint instances share one mesh and material. Revolt torches and fires share a static mesh, the crowd uses one MultiMesh, and its pose updates cap at 12 Hz within 132 m. Revolt and invasion emitters use the graphics preset's particle budget and stop outside their range or camera frustum. Photo mode reads back the viewport once per capture.

## Simulation route A* and cache (Challenge 2)

`tools/profile_sim.gd` runs a seeded 45-minute, four-lord Crossroads match on the Large map through the real autoloads and AI, timing `Game._step_world` sub-steps and every `RoadGraph.shortest_path` call. `--mode before` forces the original Dijkstra scan and disables the route cache; `--mode after` uses A* and the LRU route cache. Both runs use one fixed seed cadence, so the tables are directly comparable. The rows are nested: road queries happen inside the army and AI rows.

```bash
GODOT=$HOME/bin/godot
$GODOT --headless --path . --script res://tools/profile_sim.gd -- \
  --map crossroads --size large --minutes 45 --seed 1000 --mode before
$GODOT --headless --path . --script res://tools/profile_sim.gd -- \
  --map crossroads --size large --minutes 45 --seed 1000 --mode after
```

| Crossroads Large, seed 1000, 45 min | Before (Dijkstra, no cache) | After (A* + LRU) | Change |
| --- | ---: | ---: | ---: |
| Sim CPU per game-minute (ms) | 123.0 | 124.8 | +1.5% (run noise) |
| Sim CPU total (ms) | 5536.8 | 5614.1 | +1.4% (run noise) |
| Road shortest-path calls | 293 | 293 | same |
| Road query cache hits | 0 | 218 (74.4%) | +218 |
| Road query CPU (ms) | 12.1 | 3.6 | **−70.2%** |
| Average road query (ms) | 0.0412 | 0.0123 | **−70.1%** |

Top 10 sub-steps, before:

| Rank | Sub-step | Total (ms) | Calls | Avg (ms) |
| ---: | --- | ---: | ---: | ---: |
| 1 | life_siege_trade | 1406.7 | 2700 | 0.5210 |
| 2 | arc_events_crowns | 1277.9 | 2700 | 0.4733 |
| 3 | towns_economy_queues | 1118.1 | 2700 | 0.4141 |
| 4 | ai_controllers | 1092.5 | 2700 | 0.4046 |
| 5 | armies_battles | 494.3 | 2700 | 0.1831 |
| 6 | road_shortest_path | 12.1 | 293 | 0.0412 |

Top 10 sub-steps, after:

| Rank | Sub-step | Total (ms) | Calls | Avg (ms) |
| ---: | --- | ---: | ---: | ---: |
| 1 | life_siege_trade | 1430.6 | 2700 | 0.5298 |
| 2 | arc_events_crowns | 1312.1 | 2700 | 0.4860 |
| 3 | towns_economy_queues | 1128.2 | 2700 | 0.4179 |
| 4 | ai_controllers | 1083.0 | 2700 | 0.4011 |
| 5 | armies_battles | 509.8 | 2700 | 0.1888 |
| 6 | road_shortest_path | 3.6 | 293 | 0.0123 |

The route layer is now about 70% cheaper and the LRU removes three quarters of the path searches, but in this build road queries were only 0.2% of simulation CPU. The overall ≥40% sim-CPU target is therefore not reached by this change alone; the remaining cost is town life, the match arc and AI thinking. The fixed-tick time-slice for low-priority AI work (challenge item 3) was deliberately not landed because the determinism contract requires every decision to happen on its recorded tick. The next safe step is to measure `_life_step`, `_arc_step` and `AiController.update` internally and move pure presentation/telemetry work out of the fixed tick, not to throttle decisions.

## Determinism check

The match harness was run twice on the same checkout, before and after the route change:

```bash
./tools/playtest.sh --seeds 4 --minutes 45
```

All four seeds (1000–1003) kept the same winner, battle count, battle winners and final crowns:

| Seed | Winner | Battles | Crowns (baron/merchant/player/warlord) |
| ---: | --- | ---: | --- |
| 1000 | Baron | 6 | 8 / 6 / 8 / 8 |
| 1001 | Warlord | 11 | 9 / 9 / 10 / 10 |
| 1002 | Player | 2 | 5 / 5 / 8 / 4 |
| 1003 | Merchant | 7 | 5 / 8 / 6 / 5 |

`tests/test_road_graph_astar.gd` checks A* against Dijkstra on 200 random queries per map style (Classic, Riverlands, Highlands, Crossroads), cache invalidation and key separation, and a cold-query perf ceiling of 25 ms/query on the generated Crossroads Large graph.
