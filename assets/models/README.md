# Models

Drop `.glb` files here and map their ids in `data/models.json` (see `docs/REDESIGN_ARMIES_UI.md` 2.7).
Missing files fall back to the built-in primitive art, so the game runs with this folder empty.

Buildings use the id `bld_<building_id>` (for example `bld_town_hall`). They are scaled with the building's level. An empty node named `FlagTop` inside a building model marks where the town's coloured flag hangs.

The outside production plots also use `bld_<building_id>`. Their models fit the existing seven-metre pads, with level posts along the edge and a scorched pad and flames when burned. `field_wheat` points to the same model as `bld_farm`.

The plot buildings, wall panels, gates, infantry and army banner use the procedural Blender pipeline documented in [tools/blender/README.md](../../tools/blender/README.md).

## Town Hall pipeline

1. Concept image in Artlist (plain white background, three-quarter view, the game's palette).
2. Artlist image-to-3D (Tripo).
3. Blender cleanup: turn so the front faces +Z in Godot, scale to metres, origin at the base centre, decimate to about 5,000 triangles, 1024 px PNG colour and normal maps, no metal/roughness map, add `FlagTop` where needed.

| Model | Triangles | Notes |
| --- | --- | --- |
| `bld_town_hall.glb` | 4,999 | about 4.5 x 4.7 m, 7.5 m to the flagpole tip at level 1 |
