# Web rendering benchmark

The late-game stress scene loads five Town Hall 3 / Wall 3 towns with town life enabled, ten armies, and three concurrent battles. A 300-soldier siege and two 120-soldier road battles start together while the other five armies march. The towns also include working chimneys, two construction sites, and two burned plots.

## Reproduce

- Export with `./tools/export_web.sh` and serve `build/web` over HTTP. Open `/?stress=late&frames=30` for the strategic view. Add `&view=close` to frame the siege, or `&auto=1` to exercise the web quality sampler with a fresh browser profile.
- On desktop, run `godot -- --stress-late --stress-frames=30`. Add `--stress-close` for the siege view. `--stress-seconds=N` runs the live workload for a set duration. The original single-siege fixture remains available with `--stress` or `?stress=1`.
- Fixed-frame runs warm up for 30 frames and advance the game by 1/12 s each frame. They keep the configured graphics preset unless the web sampler is explicitly enabled. The console summary averages wall-clock frame time and rendering draw calls over the sampled frames. Node and object counts use Godot's global performance monitors. The object count includes resources as well as nodes. [Godot RenderingServer reference](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html)

## Before and after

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
