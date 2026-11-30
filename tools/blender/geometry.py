"""Geometry and colours shared by the Lumbria model generators.

Author in Blender Z-up, with the front of a building towards -Y.
The glTF exporter converts that to Godot Y-up, front +Z.
"""

from math import atan2, cos, hypot, pi, sin, tau
from random import Random

import bpy
from mathutils import Euler, Vector


# Base colours from scripts/world/palette.gd, in sRGB.
STONE = (0.62, 0.60, 0.57)
STONE_DARK = (0.45, 0.44, 0.42)
TIMBER = (0.55, 0.38, 0.22)
PLASTER = (0.90, 0.84, 0.70)
ROOF_TILE = (0.78, 0.33, 0.20)
ROOF_ORANGE = (0.86, 0.50, 0.22)
WOOD_DARK = (0.36, 0.25, 0.15)
PINE = (0.18, 0.40, 0.24)
WHEAT = (0.90, 0.78, 0.36)
SOIL = (0.45, 0.33, 0.20)
ROCK = (0.55, 0.53, 0.50)
IRON = (0.29, 0.30, 0.32)
SHADOW = (0.16, 0.13, 0.11)
BRASS = (0.72, 0.56, 0.28)
CANVAS = (0.92, 0.86, 0.70)


def shade(colour, factor):
    return tuple(min(1.0, channel * factor) for channel in colour)


class Model:
    """Collect closed, flat-shaded forms into one vertex-coloured mesh."""

    def __init__(self, name):
        self.name = name
        self.rng = Random(name)
        self.vertices = []
        self.faces = []
        self.colours = []
        self.motion_weights = {}
        self.flag_top = None
        self.chimney_top = None
        self.details = []

    def tint(self, colour, spread=0.10):
        return shade(colour, self.rng.uniform(1 - spread, 1 + spread))

    def add(self, vertices, faces, colour, rotation=None, position=(0, 0, 0)):
        offset = len(self.vertices)
        origin = Vector(position)
        for point in vertices:
            point = Vector(point)
            self.vertices.append((rotation @ point if rotation else point) + origin)
        self.faces.extend(tuple(offset + index for index in face) for face in faces)
        self.colours.extend([colour] * len(faces))

    def rings(self, rings, colour, position=(0, 0, 0), rotation=None):
        """Stack CCW horizontal rings, with the same vertex count per ring."""
        count = len(rings[0])
        faces = [tuple(reversed(range(count)))]
        for lower in range(0, (len(rings) - 1) * count, count):
            upper = lower + count
            for i in range(count):
                j = (i + 1) % count
                faces.append((lower + i, lower + j, upper + j, upper + i))
        faces.append(tuple(range(upper, upper + count)))
        self.add([point for ring in rings for point in ring], faces, colour, rotation, position)

    def box(self, position, size, colour, bevel=0, yaw=0, pitch=0, rotation=None):
        """A box with optional single-segment edge chamfers."""
        x, y, z = (dimension / 2 for dimension in size)
        b = min(bevel, x * 0.48, y * 0.48, z * 0.48)
        if not b:
            rings = [[(-x, -y, h), (x, -y, h), (x, y, h), (-x, y, h)] for h in (-z, z)]
        else:
            def outline(a, d, cut, h):
                return [
                    (-a + cut, -d, h), (a - cut, -d, h), (a, -d + cut, h), (a, d - cut, h),
                    (a - cut, d, h), (-a + cut, d, h), (-a, d - cut, h), (-a, -d + cut, h),
                ]

            rings = [
                outline(x - b * 0.75, y - b * 0.75, b * 0.25, -z),
                outline(x, y, b, -z + b),
                outline(x, y, b, z - b),
                outline(x - b * 0.75, y - b * 0.75, b * 0.25, z),
            ]
        if yaw or pitch:
            rotation = Euler((pitch, 0, yaw)).to_matrix()
        self.rings(rings, colour, position, rotation)

    def beam(self, start, end, width, colour, depth=None):
        """Square timber between two points."""
        start, end = Vector(start), Vector(end)
        direction = end - start
        rotation = Vector((0, 0, 1)).rotation_difference(direction).to_matrix()
        self.box((start + end) / 2, (width, depth or width, direction.length), colour,
                 rotation=rotation)

    def cylinder(self, position, radius, height, colour, sides=8, top=None, axis=(0, 0, 1)):
        top = radius if top is None else top
        rotation = Vector((0, 0, 1)).rotation_difference(Vector(axis)).to_matrix()
        rings = [
            [(r * cos(i * tau / sides), r * sin(i * tau / sides), h) for i in range(sides)]
            for r, h in ((radius, -height / 2), (top, height / 2))
        ]
        self.rings(rings, colour, position, rotation)

    def profile(self, outline, y_front, y_back, colour):
        """Extrude a CCW silhouette in the X/Z plane towards the rear."""
        count = len(outline)
        vertices = [(x, y, z) for y in (y_front, y_back) for x, z in outline]
        faces = [tuple(range(count)), tuple(reversed(range(count, 2 * count)))]
        for i in range(count):
            j = (i + 1) % count
            faces.append((j, i, count + i, count + j))
        self.add(vertices, faces, colour)

    def mesh_object(self, material):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        colour = mesh.color_attributes.new(name="Palette", type="BYTE_COLOR", domain="CORNER")
        for polygon, rgb in zip(mesh.polygons, self.colours):
            for loop in polygon.loop_indices:
                colour.data[loop].color_srgb = (*rgb, 1.0)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        mesh.materials.append(material)
        return obj


def masonry_base(model, x, y, width, depth, height=0.32):
    model.box((x, y, height * 0.46), (width, depth, height * 0.92), STONE_DARK, 0.07)
    model.box((x, y, height * 0.90), (width + 0.12, depth + 0.12, height * 0.2), STONE, 0.035)


def chimney(model, x, y, start, end, width, colour=STONE_DARK):
    model.chimney_top = (x, y, end + 0.12)
    model.box((x, y, (start + end) / 2), (width, width, end - start), colour, 0.08)
    for z in (end - 0.72, end - 0.24):
        model.box((x, y, z), (width + 0.13, width + 0.13, 0.13), colour, 0.029)
    # Separate rim blocks leave a dark recess visible from above.
    model.box((x, y, end - 0.039), (width * 0.84, width * 0.84, 0.08), SHADOW)
    for sign in (-1, 1):
        model.box((x + sign * width / 2, y, end + 0.04),
                  (0.15, width + 0.13, 0.15), STONE_DARK, 0.02)
        model.box((x, y + sign * width / 2, end + 0.04),
                  (width - 0.13, 0.15, 0.15), STONE_DARK, 0.02)


def roof(model, x, y, width, depth, eave, rise, colour, columns=7, rows=4):
    """Gable, overlapping staggered shingles, rake boards and ridge cap."""
    half = depth / 2
    gable = [(y - half, eave - 0.17), (y + half, eave - 0.17), (y, eave + rise)]
    ends = [[(x + side * width / 2, along, z) for along, z in gable] for side in (-1, 1)]
    model.add(ends[0] + ends[1], [(2, 1, 0), (3, 4, 5), (0, 1, 4, 3),
                                 (1, 2, 5, 4), (2, 0, 3, 5)], WOOD_DARK)
    tile_w = width / columns
    tile_l = hypot(half, rise) / rows
    for side in (-1, 1):
        for row in range(rows):
            t = (row + 0.5) / rows
            for col in range(columns + row % 2):
                start = max(0, (col - 0.5 * (row % 2)) * tile_w)
                end = min(width, (col + 1 - 0.5 * (row % 2)) * tile_w)
                model.box(
                    (x - width / 2 + (start + end) / 2, y + side * half * (1 - t), eave + t * rise + 0.035),
                    (end - start - 0.018, tile_l + 0.055, 0.115), model.tint(colour),
                    pitch=-side * atan2(rise, half),
                )
        model.beam((x - width / 2, y + side * half, eave - 0.075),
                   (x + width / 2, y + side * half, eave - 0.075), 0.14, shade(colour, 0.70))
        for end in (-1, 1):
            edge = x + end * width / 2
            model.beam((edge, y + side * half, eave), (edge, y, eave + rise + 0.06),
                       0.13, shade(colour, 0.74))
    for i in range(columns):
        cx = x - width / 2 + tile_w * (i + 0.5)
        model.box((cx, y, eave + rise + 0.06), (tile_w - 0.022, 0.20, 0.13),
                  model.tint(colour), 0.035 if i in (0, columns - 1) else 0)


def door(model, x, y, base, width, height):
    model.box((x, y, base + height / 2), (width + 0.18, 0.15, height + 0.11), WOOD_DARK, 0.05)
    plank = width / 4
    for i in range(4):
        model.box((x + (i - 1.5) * plank, y - 0.085, base + height / 2),
                  (plank - 0.016, 0.05, height), model.tint(TIMBER))
    for z in (base + height * 0.25, base + height * 0.77):
        model.box((x, y - 0.12, z), (width, 0.07, 0.09), WOOD_DARK)
    model.box((x + width * 0.24, y - 0.17, base + height * 0.46), (0.08, 0.05, 0.11), BRASS)


def window(model, x, y, z, width=0.58, height=0.65, colour=TIMBER):
    model.box((x, y, z), (width + 0.15, 0.13, height + 0.15), colour)
    model.box((x, y - 0.07, z), (width, 0.04, height), SHADOW)
    model.box((x, y - 0.105, z), (0.046, 0.05, height), colour)
    model.box((x, y - 0.105, z), (width, 0.05, 0.048), colour)
    model.box((x, y - 0.08, z - height / 2 - 0.045), (width + 0.25, 0.23, 0.095), colour)


def barrel(model, x, y, z=0, radius=0.23, height=0.56):
    rings = [
        [(r * radius * cos(i * tau / 9), r * radius * sin(i * tau / 9), z + h * height)
         for i in range(9)]
        for r, h in ((0.82, 0), (1, 0.32), (1, 0.68), (0.82, 1))
    ]
    model.rings(rings, TIMBER, (x, y, 0))
    for h in (0.30, 0.70):
        model.cylinder((x, y, z + height * h), radius * 1.02, height * 0.12, IRON, 9)
    model.cylinder((x, y, z + height * 0.989), radius * 0.75, 0.02, WOOD_DARK, 9)


def log(model, x, y, z, length, radius=0.15, axis=(1, 0, 0)):
    center = Vector((x, y, z))
    direction = Vector(axis).normalized()
    model.cylinder(center, radius, length, model.tint(WOOD_DARK), 7, axis=direction)
    for sign in (-1, 1):
        end = center + direction * (sign * (length / 2 + 0.008))
        model.cylinder(end, radius * 0.83, 0.025, shade(TIMBER, 1.3), 7, axis=direction)


def boulder(model, x, y, base, width, depth, height, colour=ROCK):
    corners = [
        (cos(i * tau / 7) * model.rng.uniform(0.82, 1.0),
         sin(i * tau / 7) * model.rng.uniform(0.82, 1.0))
        for i in range(7)
    ]
    rings = []
    for scale, z, offset in ((0.78, 0.0, 0.0), (1.0, 0.43, 0.0), (0.52, 1.0, -0.10)):
        rings.append([((a * scale + offset) * width / 2, b * scale * depth / 2,
                       base + (z * model.rng.uniform(0.88, 1.0)) * height)
                      for a, b in corners])
    model.rings(rings, model.tint(colour, 0.14), (x, y, 0))


def flagpole(model, x, y, base, height=0.95):
    top = base + height
    model.cylinder((x, y, base + height / 2), 0.045, height, WOOD_DARK, 6)
    model.cylinder((x, y, top), 0.085, 0.12, BRASS, 6, top=0.045)
    model.flag_top = (x, y, top)


def target_butt(model, x, y, base, front_leg_depth=0.56):
    """A straw target facing the firing line, on a timber tripod."""
    for dx in (-0.39, 0.39):
        model.beam((x + dx, y - front_leg_depth, base), (x, y, base + 1.54), 0.11, TIMBER)
    model.beam((x, y + 0.38, base), (x, y, base + 1.54), 0.11, WOOD_DARK)
    for radius, offset, colour in ((0.49, -0.06, WHEAT), (0.36, -0.16, PLASTER),
                                   (0.23, -0.20, ROOF_TILE), (0.11, -0.24, WOOD_DARK)):
        model.cylinder((x, y + offset, base + 0.85), radius, 0.10, colour, 12, axis=(0, 1, 0))
