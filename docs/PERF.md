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
