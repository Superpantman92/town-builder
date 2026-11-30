"""Build the original Lumbria models and export binary glTF scenes."""

import argparse
import sys
from pathlib import Path

import bpy

# Blender --python does not put the script directory on sys.path.
SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

import buildings
import defenses
import production
import units
from geometry import Model


MODELS = {
    "bld_woodcutter": production.woodcutter,
    "bld_quarry": production.quarry,
    "bld_iron_mine": production.iron_mine,
    "bld_farm": production.farm,
    "bld_sawmill": buildings.sawmill,
    "bld_stonemason": buildings.stonemason,
    "bld_foundry": buildings.foundry,
    "bld_mill": buildings.mill,
    "bld_watchtower": buildings.watchtower,
    "bld_military": buildings.military,
    "bld_military_l2": lambda model: buildings.military(model, 2),
    "bld_military_l3": lambda model: buildings.military(model, 3),
    "bld_military_l4": lambda model: buildings.military(model, 4),
    "bld_siege_workshop": buildings.siege_workshop,
    "bld_blacksmith": buildings.blacksmith,
    "bld_market": buildings.market,
    "bld_embassy": buildings.embassy,
    "bld_storehouse": buildings.storehouse,
    "wall_segment": defenses.wall_segment,
    "wall_tower": defenses.wall_tower,
    "wall_gate": defenses.wall_gate,
    "wall_segment_t1": defenses.wall_segment_t1,
    "wall_tower_t1": defenses.wall_tower_t1,
    "wall_gate_t1": defenses.wall_gate_t1,
    "wall_segment_t2": defenses.wall_segment_t2,
    "wall_tower_t2": defenses.wall_tower_t2,
    "wall_gate_t2": defenses.wall_gate_t2,
    "wall_segment_t3": defenses.wall_segment_t3,
    "wall_tower_t3": defenses.wall_tower_t3,
    "wall_gate_t3": defenses.wall_gate_t3,
    "wall_gate_broken": defenses.wall_gate_broken,
    "wall_breach": defenses.wall_breach,
    "unit_footman": units.footman,
    "unit_spearman": units.spearman,
    "unit_slinger": units.slinger,
    "unit_bowman": units.bowman,
    "unit_catapult": units.catapult,
    "unit_commander": units.commander,
    "army_banner": units.army_banner,
}


def palette_material():
    material = bpy.data.materials.new("Lumbria Palette")
    material.use_nodes = True
    material.use_backface_culling = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = 0.88
    colours = material.node_tree.nodes.new("ShaderNodeVertexColor")
    colours.layer_name = "Palette"
    material.node_tree.links.new(colours.outputs["Color"], shader.inputs["Base Color"])
    return material


def prepare_mesh(model, material):
    obj = model.mesh_object(material)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # Pack non-overlapping UV islands for future texture work.
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)

    if model.motion_weights:
        # TEXCOORD_1.x is the weight used by the battle equipment shader.
        weights = obj.data.uv_layers.new(name="BattleMotion", do_init=False)
        for loop in obj.data.loops:
            weights.data[loop.index].uv = (model.motion_weights.get(loop.vertex_index, 0.0), 0.0)

    obj.data.calc_loop_triangles()
    return obj


def export(asset_id, output, material):
    model = Model(asset_id)
    MODELS[asset_id](model)
    is_army_model = asset_id.startswith("unit_") or asset_id == "army_banner"
    if is_army_model:
        # Turn the posed figures so their front exports towards Godot -Z.
        for point in model.vertices:
            point.x *= -1
            point.y *= -1
    meshes = [prepare_mesh(model, material), *(prepare_mesh(detail, material) for detail in model.details)]
    for obj in meshes:
        obj.select_set(True)
    for name, position in (("FlagTop", model.flag_top), ("ChimneyTop", model.chimney_top)):
        if position is not None:
            marker = bpy.data.objects.new(name, None)
            bpy.context.collection.objects.link(marker)
            marker.location = position
            marker.select_set(True)
    triangles = sum(len(obj.data.loop_triangles) for obj in meshes)
    limit = 750 if is_army_model else 4999
    if asset_id.startswith("wall_"):
        limit = 1200
    if triangles > limit:
        raise ValueError(f"{asset_id}: {triangles} triangles exceed the {limit} triangle budget")
    bpy.ops.export_scene.gltf(
        filepath=str(output / f"{asset_id}.glb"),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_cameras=False,
        export_lights=False,
    )
    print(f"{asset_id}: {triangles:,} triangles", flush=True)
    for node in list(bpy.context.selected_objects):
        bpy.data.objects.remove(node, do_unlink=True)
    for part in (model, *model.details):
        bpy.data.meshes.remove(bpy.data.meshes[part.name])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=SCRIPT_DIR.parents[1] / "assets" / "models")
    parser.add_argument("models", nargs="*", metavar="MODEL_ID")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    ids = args.models or list(MODELS)
    for asset_id in ids:
        if asset_id not in MODELS:
            parser.error(f"unknown model id: {asset_id}")
    args.output.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    material = palette_material()
    for asset_id in ids:
        export(asset_id, args.output, material)


if __name__ == "__main__":
    main()
