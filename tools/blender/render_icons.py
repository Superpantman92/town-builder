"""Render the game's low-poly inventory art to transparent PNGs.

Run from the repo root with blender -b -t 4 --python tools/blender/render_icons.py.
"""

import json
import sys
from math import cos, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
ROOT = SCRIPT_DIR.parents[1]
sys.path.insert(0, str(SCRIPT_DIR))

import units
from export import MODELS, palette_material
from geometry import BRASS, IRON, ROCK, STONE, TIMBER, WHEAT, WOOD_DARK, Model, log

STEEL = (0.68, 0.76, 0.81)
BLUE = (0.21, 0.43, 0.61)
RED = (0.62, 0.22, 0.17)
GOLD = (0.96, 0.70, 0.25)


def wood(m):
    for x, z in [(-0.27, 0.24), (0.27, 0.24), (0, 0.67)]:
        log(m, x, 0, z, 1.7, 0.25, axis=(0, 1, 0))


def stone(m):
    for x, y, r, h in [(-0.45, -0.12, 0.50, 0.76), (0.34, 0.12, 0.57, 0.93), (-0.12, -0.48, 0.28, 0.53)]:
        m.cylinder((x, y, h / 2), r, h, ROCK, 5, top=r * 0.58)


def iron(m):
    for x, y, z in [(-0.34, -0.12, 0.14), (0.34, 0.12, 0.14), (0, 0.04, 0.41)]:
        m.box((x, y, z), (0.63, 1.44, 0.28), STEEL, 0.12, yaw=0.18)


def grain(m):
    for i in range(7):
        a = i * tau / 7
        x, y = cos(a), sin(a)
        tip = (x * 0.48, y * 0.48, 1.17 + 0.10 * (i % 3))
        m.beam((x * 0.24, y * 0.24, 0), tip, 0.045, BRASS)
        for j in range(3):
            m.cylinder((tip[0] * (0.73 + j * 0.16), tip[1] * (0.73 + j * 0.16),
                        tip[2] - 0.24 + j * 0.13), 0.105, 0.2, WHEAT, 6, top=0.055)
    m.cylinder((0, 0, 0.57), 0.26, 0.13, RED, 10)


def gold(m):
    for x, y, count in [(-0.34, 0.14, 4), (0.31, 0.04, 3), (0.03, -0.43, 1)]:
        for i in range(count):
            m.cylinder((x, y, 0.065 + i * 0.14), 0.35, 0.12, GOLD, 12)
            m.cylinder((x, y, 0.128 + i * 0.14), 0.26, 0.019, BRASS, 12)


def sword(m, start, end):
    a, b = Vector(start), Vector(end)
    hilt = a.lerp(b, 0.22)
    m.beam(a, hilt, 0.13, WOOD_DARK)
    m.beam(hilt - Vector((0.23, 0, 0)), hilt + Vector((0.23, 0, 0)), 0.10, GOLD)
    m.beam(hilt, b, 0.19, STEEL, 0.09)


def shield(m, colour):
    shape = [(-0.50, 0.92), (-0.34, 0.38), (0, 0.12), (0.34, 0.38), (0.50, 0.92),
             (0.36, 1.18), (-0.36, 1.18)]
    m.profile(shape, -0.15, 0.05, BRASS)
    m.profile([(x * 0.83, 0.66 + (z - 0.66) * 0.84) for x, z in shape], -0.185, -0.135, colour)
    m.cylinder((0, -0.21, 0.68), 0.15, 0.16, STEEL, 8, top=0.12, axis=(0, -1, 0))


def drillmaster(m):
    sword(m, (-0.55, 0, 0.10), (0.51, 0, 1.31))
    sword(m, (0.55, -0.13, 0.10), (-0.51, -0.13, 1.31))


def hawkeye(m):
    for radius, y, colour in [(0.60, 0.08, TIMBER), (0.50, -0.01, BLUE), (0.33, -0.08, WHEAT), (0.16, -0.15, RED)]:
        m.cylinder((0, y, 0.66), radius, 0.08, colour, 12, axis=(0, 1, 0))
    m.beam((0, -0.20, 0.66), (-0.50, -0.81, 1.10), 0.062, STEEL)
    m.box((-0.51, -0.80, 1.12), (0.16, 0.11, 0.17), RED, 0.03)


def raider(m):
    m.cylinder((0.15, 0, 0.28), 0.37, 0.55, TIMBER, 8, top=0.31)
    m.cylinder((0.15, 0, 0.54), 0.31, 0.12, GOLD, 8, top=0.20)
    sword(m, (-0.45, -0.15, 0.12), (0.22, -0.15, 1.17))


def reckless(m):
    m.cylinder((0, 0, 0.32), 0.33, 0.56, RED, 6, top=0.28)
    for a in range(5):
        angle = a * tau / 5
        m.cylinder((cos(angle) * 0.15, sin(angle) * 0.15, 0.69), 0.25, 0.79 - 0.08 * a,
                   GOLD if a % 2 == 0 else RED, 5, top=0.01, axis=(cos(angle) * 0.28, sin(angle) * 0.28, 1))


def siegewright(m):
    m.beam((-0.44, 0, 0.04), (0.24, 0, 1.02), 0.16, TIMBER)
    m.box((0.19, 0, 0.93), (0.86, 0.37, 0.33), IRON, 0.06, pitch=0.25, yaw=-0.33)
    m.box((0.09, -0.16, 0.93), (0.41, 0.06, 0.22), STEEL, 0.04, yaw=-0.33)


def stalwart(m):
    for z, r, h in [(0.09, 0.52, 0.18), (0.45, 0.39, 0.61), (0.80, 0.50, 0.18)]:
        m.cylinder((0, 0, z), r, h, STONE, 8, top=r * 0.94)
    for i in range(6):
        a = i * tau / 6
        m.box((cos(a) * 0.36, sin(a) * 0.36, 0.99), (0.23, 0.23, 0.24), STONE, 0.035, yaw=a)


def portrait(m):
    m.box((0, 0, 0.27), (0.91, 0.47, 0.50), BLUE, 0.14)
    m.box((0, 0, 0.61), (0.45, 0.41, 0.50), units.FACE, 0.12)
    m.box((0, -0.181, 0.47), (0.43, 0.11, 0.18), WOOD_DARK, 0.05)
    m.cylinder((0, 0, 0.89), 0.32, 0.23, STEEL, 8, top=0.25)
    m.cylinder((0, 0, 1.02), 0.24, 0.23, STEEL, 8, top=0.055)
    m.box((0, -0.04, 1.17), (0.11, 0.41, 0.19), RED, 0.04)
    m.box((0, -0.28, 0.79), (0.072, 0.08, 0.20), GOLD, 0.02)


def veteran(m, make):
    make(m)
    m.box((0, 0.02, 1.50), (0.091, 0.30, 0.17), RED, 0.025)
    m.box((0, -0.20, 0.68), (0.15, 0.038, 0.085), GOLD, 0.015)


def crossbow(m, heavy=False):
    units.soldier(m, BLUE if heavy else (0.56, 0.35, 0.22), heavy)
    spread = 0.62 if heavy else 0.48
    m.beam((-0.16, 0.11, 0.89), (-0.20, -0.83, 0.96), 0.115, TIMBER)
    for x in (-spread, spread):
        m.beam((-0.20, -0.77, 0.97), (-0.20 + x, -0.63, 0.95), 0.076, STEEL if heavy else GOLD)
        m.beam((-0.20 + x, -0.63, 0.95), (-0.20, -0.28, 0.93), 0.032, units.TRIM)
    if heavy:
        m.box((0, 0, 1.50), (0.085, 0.28, 0.16), RED, 0.025)


def ram(m):
    for x in (-0.57, 0.57):
        m.box((x, 0, 0.89), (0.13, 1.75, 0.94), TIMBER, 0.04)
        for y in (-0.57, 0.60):
            m.cylinder((x * 1.31, y, 0.27), 0.27, 0.18, WOOD_DARK, 10, axis=(1, 0, 0))
    m.beam((0, -1.26, 0.60), (0, 0.70, 0.60), 0.22, IRON)
    m.beam((-0.65, 0, 1.26), (0, 0, 1.61), 0.15, RED, 1.88)
    m.beam((0, 0, 1.61), (0.65, 0, 1.26), 0.15, RED, 1.88)


UNIT_ART = {
    "footman": units.footman, "spearman": units.spearman, "slinger": units.slinger,
    "trained_footman": lambda m: veteran(m, units.footman),
    "trained_spearman": lambda m: veteran(m, units.spearman), "bowman": units.bowman,
    "skilled_bowman": lambda m: veteran(m, units.bowman), "crossbowman": crossbow,
    "skilled_arbalest": lambda m: crossbow(m, heavy=True), "catapult": units.catapult, "siege_engine": ram,
}
TRAIT_ART = {
    "drillmaster": drillmaster, "hawkeye": hawkeye, "iron_will": lambda m: shield(m, IRON),
    "raider": raider, "reckless": reckless, "shieldbearer": lambda m: shield(m, BLUE),
    "siegewright": siegewright, "stalwart": stalwart,
}
RESOURCE_ART = {"wood": wood, "stone": stone, "iron": iron, "grain": grain, "gold": gold}


def ids(file, key):
    return [item["id"] for item in json.loads((ROOT / "data" / file).read_text())[key]]


def definitions():
    for id_ in ids("economy.json", "buildings"):
        name = "wall_gate_t2" if id_ == "wall" else "bld_" + id_
        yield id_, MODELS.get(name) or ROOT / "assets" / "models" / (name + ".glb"), (4, -7, 4.5)
    for id_ in ids("units.json", "units"):
        yield id_, UNIT_ART[id_], (2.6, -8, 2.4)
    for id_ in ids("resources.json", "resources"):
        yield id_, RESOURCE_ART[id_], (4, -7, 4.5)
    for id_ in json.loads((ROOT / "data" / "commanders.json").read_text())["traits"]:
        yield id_, TRAIT_ART[id_], (2.6, -8, 3.8)
    yield "commander", portrait, (2.6, -8, 2.4)


def place_camera(camera, objects, direction):
    camera.rotation_euler = (-Vector(direction)).to_track_quat('-Z', 'Y').to_euler()
    rotation = camera.rotation_euler.to_matrix()
    points = [rotation.transposed() @ (obj.matrix_world @ vertex.co)
              for obj in objects if obj.type == "MESH" for vertex in obj.data.vertices]
    low = Vector(tuple(min(p[i] for p in points) for i in range(3)))
    high = Vector(tuple(max(p[i] for p in points) for i in range(3)))
    camera.location = rotation @ ((high + low) / 2) + Vector(direction).normalized() * 15
    camera.data.ortho_scale = max((high - low)[:2]) * 1.12


def add_light(name, position, power, size, colour):
    lamp = bpy.data.lights.new(name, 'AREA')
    lamp.energy, lamp.shape, lamp.size, lamp.color = power, 'DISK', size, colour
    node = bpy.data.objects.new(name, lamp)
    bpy.context.collection.objects.link(node)
    node.location = position
    node.rotation_euler = (-Vector(position)).to_track_quat('-Z', 'Y').to_euler()


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    scene.render.resolution_x = scene.render.resolution_y = 96
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.color_mode = 'RGBA'
    scene.view_settings.view_transform = 'AgX'
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes.get('Background').inputs['Color'].default_value = (0.37, 0.42, 0.51, 1)
    scene.world.node_tree.nodes.get('Background').inputs['Strength'].default_value = 0.6
    for name, pos, power, size, colour in [
        ("Key", (-4, -7, 9), 1850, 7, (1, 0.83, 0.64)),
        ("Fill", (6, -4, 5), 920, 6, (0.70, 0.84, 1)),
        ("Rim", (2, 5, 8), 2000, 6, (1, 0.90, 0.72)),
    ]:
        add_light(name, pos, power, size, colour)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    bpy.context.collection.objects.link(camera)
    camera.data.type = 'ORTHO'
    scene.camera = camera
    material = palette_material()
    output = ROOT / 'assets' / 'icons' / 'rendered'
    output.mkdir(parents=True, exist_ok=True)
    only = set(sys.argv[sys.argv.index('--') + 1:]) if '--' in sys.argv else set()
    catalog = list(definitions())
    unknown = only - {name for name, _, _ in catalog}
    if unknown:
        raise ValueError(f"Unknown icon IDs: {', '.join(sorted(unknown))}")
    for name, make, direction in catalog:
        if only and name not in only:
            continue
        if isinstance(make, Path):
            before = set(scene.objects)
            bpy.ops.import_scene.gltf(filepath=str(make))
            parts = list(set(scene.objects) - before)
        else:
            model = Model(name)
            make(model)
            parts = [part.mesh_object(material) for part in (model, *model.details)]
        bpy.context.view_layer.update()
        place_camera(camera, parts, direction)
        scene.render.filepath = str(output / (name + '.png'))
        bpy.ops.render.render(write_still=True)
        for part in parts:
            bpy.data.objects.remove(part, do_unlink=True)


if __name__ == '__main__':
    main()
