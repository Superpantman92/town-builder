"""Outer plots, authored to fit the existing seven-metre pads."""

from geometry import (
    BRASS, IRON, Model, PINE, ROCK, ROOF_ORANGE, SHADOW, SOIL, STONE, STONE_DARK,
    TIMBER, WHEAT, WOOD_DARK, barrel, boulder, chimney, log, roof, shade,
)


def pad(model, colour):
    model.box((0, 0, 0.12), (6.9, 6.9, 0.24), SOIL, 0.1)
    model.box((0, 0, 0.23), (6.72, 6.72, 0.10), colour, 0.035)


def pine(model, x, y, scale):
    model.cylinder((x, y, 0.71), 0.15 * scale, 0.90, WOOD_DARK, 6, top=0.12 * scale)
    for base, radius, height, light in ((0.65, 0.86, 1.26, 0.75),
                                        (1.26, 0.70, 1.20, 0.94),
                                        (1.82, 0.49, 1.14, 1.12)):
        model.cylinder((x, y, 0.25 + (base + height / 2) * scale), radius * scale,
                       height * scale, model.tint(shade(PINE, light)), 7, top=0.06 * scale)


def woodpile(model, x, y, z, length, count=3):
    for row in range(2):
        for i in range(count - row):
            log(model, x, y + (i - (count - row - 1) / 2) * 0.34,
                z + row * 0.25, length + model.rng.uniform(-0.13, 0.13))


def woodcutter(model):
    pad(model, (0.34, 0.44, 0.26))
    model.box((0.0, -0.57, 0.27), (4.0, 4.6, 0.07), (0.54, 0.42, 0.26), 0.03, yaw=-0.13)
    for x, y, scale in (
        (-2.40, 2.34, 1.10), (-0.90, 2.42, 0.83), (0.58, 2.20, 1.20),
        (2.10, 2.38, 0.93), (2.40, 1.04, 1.03), (-2.45, 0.70, 0.88),
        (-2.50, -1.00, 0.70),
    ):
        pine(model, x, y, scale)
    for x, y, radius in ((1.92, -1.4, 0.27), (-1.63, -0.66, 0.22), (0.78, 0.60, 0.28)):
        model.cylinder((x, y, 0.44), radius, 0.35, WOOD_DARK, 7, top=radius * 0.9)
        model.cylinder((x, y, 0.618), radius * 0.78, 0.025, shade(TIMBER, 1.36), 7)
    # Open work shelter and stacked logs share the clearing.
    for x in (-1.14, 0.47):
        for y in (-0.16, 1.21):
            model.box((x, y, 0.95), (0.14, 0.14, 1.38), WOOD_DARK, 0.027)
    roof(model, -0.34, 0.53, 1.97, 1.73, 1.64, 0.53, ROOF_ORANGE, columns=4, rows=3)
    chimney(model, -0.86, 0.78, 1.57, 2.74, 0.42)
    model.box((-0.34, 0.34, 0.86), (1.42, 0.54, 0.13), TIMBER, 0.035)
    woodpile(model, -0.67, -2.24, 0.48, 2.3)
    woodpile(model, 1.87, -0.31, 0.47, 1.4)
    model.beam((1.87, -1.52, 0.59), (2.23, -1.45, 1.12), 0.07, TIMBER)
    model.box((2.18, -1.48, 1.10), (0.32, 0.09, 0.17), IRON, 0.024, pitch=0.25)


def quarry(model):
    pad(model, (0.53, 0.51, 0.44))
    model.box((0, 0.23, 0.29), (4.7, 4.1, 0.12), STONE_DARK, 0.045)
    # Broken courses frame a recessed floor, with a ramp between the front cuts.
    for x, y, width, depth, tiers in (
        (0, 2.30, 5.10, 1.12, 3), (-2.44, 0.35, 1.10, 3.38, 3),
        (2.38, 0.40, 1.34, 3.58, 3), (-1.82, -1.75, 2.25, 0.82, 2),
        (2.04, -1.72, 1.60, 0.91, 2),
    ):
        for tier in range(tiers):
            lengthwise = width > depth
            length = (width if lengthwise else depth) - tier * 0.20
            cross = (depth if lengthwise else width) - tier * 0.23
            count = round(length / 0.72)
            for i in range(count):
                along = (i + 0.5) * length / count - length / 2
                w = length / count - model.rng.uniform(0.02, 0.07)
                xy = (x + along, y) if lengthwise else (x, y + along)
                dims = (w, cross, 0.38) if lengthwise else (cross, w, 0.38)
                model.box((*xy, 0.43 + tier * 0.34), dims, model.tint(STONE, 0.13),
                          0.055, yaw=model.rng.uniform(-0.07, 0.07))
    for x, y, size, angle in ((-1.38, 0.64, 0.66, 0.1), (0.81, 1.22, 0.61, 0.12),
                              (1.02, -0.55, 0.84, -0.28), (-2.22, -2.66, 0.62, 0.11),
                              (-2.60, -2.65, 0.47, -0.32), (-1.88, -2.88, 0.43, 0.32)):
        model.box((x, y, 0.34 + size * 0.3), (size, size * 0.77, size * 0.63),
                  model.tint(ROCK, 0.18), 0.07, yaw=angle)
    # Lifting frame and a hewn slab on trestles.
    for y in (-2.32, -0.69):
        model.beam((2.32, y, 0.37), (2.26, y, 2.40), 0.17, WOOD_DARK)
        model.beam((2.92, y, 0.37), (2.26, y, 2.40), 0.14, TIMBER)
    model.beam((2.26, -2.52, 2.43), (2.26, -0.50, 2.43), 0.21, TIMBER)
    model.beam((2.22, -1.53, 2.45), (1.04, -1.53, 2.45), 0.18, WOOD_DARK)
    model.cylinder((1.05, -1.53, 1.64), 0.033, 1.55, BRASS, 5)
    model.beam((1.05, -1.53, 0.91), (0.73, -1.53, 0.56), 0.043, BRASS)
    model.beam((1.05, -1.53, 0.91), (1.35, -1.53, 0.56), 0.043, BRASS)
    model.box((1.05, -1.53, 0.51), (0.82, 0.61, 0.32), STONE, 0.05, yaw=0.05)


def iron_mine(model):
    pad(model, (0.43, 0.35, 0.29))
    model.box((0, -0.7, 0.28), (2.13, 5.20, 0.10), shade(ROCK, 0.71), 0.045)
    # Faceted rock shoulders, layered over a real recessed tunnel silhouette.
    for x, y, base, w, d, h in (
        (-2.28, 1.20, 0.25, 2.21, 3.08, 1.28), (-1.59, 0.83, 0.25, 1.89, 2.32, 2.07),
        (1.56, 0.76, 0.25, 1.73, 2.44, 2.22), (2.30, 1.20, 0.25, 2.03, 3.08, 1.55),
        (0.19, 1.91, 0.25, 4.09, 2.80, 2.54), (-0.31, 1.28, 1.20, 3.35, 2.83, 2.04),
        (0.23, 0.39, 1.70, 2.73, 1.94, 1.39), (-2.43, -0.24, 0.25, 1.38, 1.72, 1.02),
        (2.56, -0.16, 0.25, 1.31, 1.43, 0.89),
    ):
        boulder(model, x, y, base, w, d, h, STONE_DARK)
    model.profile([(-0.93, 0.28), (0.93, 0.28), (0.93, 1.47),
                   (0.58, 1.86), (-0.58, 1.86), (-0.93, 1.47)], 0.03, 0.2, SHADOW)
    for x in (-0.91, 0.91):
        model.beam((x * 1.13, -0.51, 0.28), (x, -0.51, 1.63), 0.19, TIMBER)
        model.beam((x, -0.51, 1.58), (x * 0.64, -0.51, 1.97), 0.19, TIMBER)
        model.beam((x, -0.45, 1.58), (x, 0.05, 1.58), 0.14, WOOD_DARK)
        model.box((x * 1.08, -0.627, 0.49), (0.23, 0.065, 0.16), IRON)
    model.beam((-0.64, -0.51, 1.97), (0.64, -0.51, 1.97), 0.22, WOOD_DARK)
    for i in range(10):
        model.box((0, -3.12 + 0.32 * i, 0.34), (1.00, 0.145, 0.095), model.tint(TIMBER))
    for x in (-0.32, 0.32):
        model.box((x, -1.60, 0.402), (0.076, 3.22, 0.065), IRON)
    # Ore cart: broad iron rim, tapered body, exposed wheels and rusty ore.
    for x in (-0.49, 0.49):
        for y in (-2.47, -1.90):
            model.cylinder((x, y, 0.56), 0.164, 0.10, IRON, 9, axis=(1, 0, 0))
            model.cylinder((x * 1.14, y, 0.56), 0.07, 0.034, BRASS, 7, axis=(1, 0, 0))
    model.box((0, -2.18, 0.76), (0.83, 0.90, 0.42), WOOD_DARK, 0.08)
    model.box((0, -2.18, 0.96), (0.91, 0.97, 0.09), IRON, 0.024)
    for x, y in ((-0.22, -2.43), (0.20, -2.38), (0.10, -2.07), (-0.19, -1.93)):
        model.box((x, y, 1.03), (0.25, 0.27, 0.16), model.tint((0.57, 0.32, 0.22)), 0.032, yaw=x * 5)
    for i in range(7):
        x = 1.75 + 0.39 * (i % 3)
        y = -2.51 + 0.38 * (i // 3)
        model.box((x, y, 0.39), (0.38, 0.32, 0.28), model.tint((0.49, 0.31, 0.23)),
                  0.045, yaw=i)
    barrel(model, -2.11, -1.70, 0.28)


def farm(model):
    pad(model, (0.49, 0.36, 0.21))
    crops = Model("Crops")
    model.details.append(crops)
    for i in range(6):
        x = (i - 2.5) * 0.92
        model.box((x, 0.29, 0.29), (0.70, 5.71, 0.14), model.tint(SOIL), 0.05)
        # Clumps give the crop rows texture and a staggered golden silhouette.
        for j in range(21):
            px = x + model.rng.uniform(-0.23, 0.23)
            py = -2.38 + j * 0.264 + model.rng.uniform(-0.07, 0.07)
            h = model.rng.uniform(0.24, 0.43)
            crops.cylinder((px, py, 0.35 + h / 2), 0.068, h, shade(WHEAT, 0.67), 4, top=0.025)
            crops.cylinder((px, py, 0.35 + h), 0.092, 0.21,
                           model.tint(WHEAT, 0.20), 4, top=0.018,
                           axis=(model.rng.uniform(-0.4, 0.4), 0.23, 1))
    for x in (-2.87, 2.87):
        for y in (-2.93, -1.52, -0.11, 1.30, 2.71):
            model.box((x, y, 0.59), (0.13, 0.15, 0.67), TIMBER, 0.028)
        for z in (0.50, 0.72):
            model.box((x, -0.11, z), (0.10, 5.70, 0.10), WOOD_DARK)
    for x, y, z in ((0.58, -2.99, 0.47), (1.13, -2.91, 0.46), (0.86, -2.94, 0.83)):
        model.box((x, y, z), (0.53, 0.51, 0.36), model.tint(WHEAT), 0.065, yaw=0.09)
        for tie in (-0.14, 0.14):
            model.box((x + tie, y, z), (0.025, 0.513, 0.364), shade(TIMBER, 1.2))
