# Regenerate the Blender models

With Blender 5.0 available, run this from the repository root.

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/blender/export.py
```

On Ubuntu, the distro Blender package uses the system NumPy package (`python3-numpy`) for glTF export. Blender's standalone distributions include NumPy.

Pass IDs after `--` to export individual models. Use `--output` to write to a different directory.

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/blender/export.py -- bld_quarry bld_sawmill wall_gate
```

Generated meshes use one surface, flat normals, packed UVs and a vertex-coloured material. The palette starts with the colours in `scripts/world/palette.gd`. Model dimensions are in metres, with the origin at ground level. Buildings face Blender −Y, which becomes Godot +Z on export. Units and the army banner face Godot −Z and use neutral vertex colours for team tinting. Flagged buildings export a `FlagTop` marker for the owner's flag. Production buildings with chimneys export a `ChimneyTop` marker for smoke. The farm exports a separate `Crops` mesh so the wheat can sway independently of the fences and ground.

The bowman, slinger, spearman and catapult export a second UV layer, `BattleMotion`. Its X coordinate weights vertices for bow draw or weapon rotation in `scripts/world/battle_equipment.gdshader`. Keep the shader's rotation pivots aligned with the grip and axle positions in `units.py` when changing these models.

The generator prints triangle counts and checks the mesh budgets. The existing Town Hall is a separate asset. After regenerating, run `./tools/run_tests.sh` to import the GLBs and check scene wiring. Commit the GLBs with the corresponding Godot `.import` metadata.

For a new model, open its Godot Advanced Import Settings and set the `Lumbria Palette` material to use the external `res://assets/models/lumbria_palette.tres`. Godot uses that shared material to display the embedded vertex colours. Existing models already have this setting in their `.import` files.

## Inventory icons and commander portrait

Run from the repository root with Blender 5.0.1. The renderer reads the existing
unit, building, resource, and commander-trait IDs and writes 96 × 96 transparent
PNGs to `assets/icons/rendered/`. Building renders share the model generators and
use the shipped GLB for the Town Hall. Unit variants and trait emblems use the
same low-poly geometry helpers. To update just a few images, put their IDs after `--`.

```sh
blender -b -t 4 --python-exit-code 1 --python tools/blender/render_icons.py
blender -b -t 4 --python-exit-code 1 --python tools/blender/render_icons.py -- siege_engine hawkeye
```

Reimport in Godot and commit the matching `.png.import` files with the images.
