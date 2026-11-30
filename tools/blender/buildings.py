"""Economic, military and civic buildings for the inside plots."""

from math import cos, sin, tau

from geometry import (
    BRASS, CANVAS, IRON, PLASTER, ROCK, ROOF_ORANGE, ROOF_TILE, SHADOW,
    STONE, STONE_DARK, TIMBER, WHEAT, WOOD_DARK, barrel, door, flagpole,
    log, masonry_base, roof, shade, target_butt, window,
)
from production import woodpile


def cottage(model, width, depth, eave, rise, walls=PLASTER, tiles=ROOF_TILE, y=0):
    masonry_base(model, 0, y, width + 0.08, depth + 0.08)
    model.box((0, y, eave / 2 + 0.12), (width, depth, eave - 0.24), walls, 0.085)
    for x in (-width / 2, width / 2):
        for py in (y - depth / 2, y + depth / 2):
            model.box((x, py, eave / 2 + 0.10), (0.19, 0.19, eave - 0.20), WOOD_DARK, 0.028)
    for z in (0.43, eave - 0.16):
        model.box((0, y, z), (width + 0.14, depth + 0.14, 0.17), WOOD_DARK, 0.025)
    roof(model, 0, y, width + 0.46, depth + 0.53, eave, rise, tiles)


def chimney(model, x, y, start, end, width, colour=STONE_DARK):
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


def arch(model, x, y, base, width, height, colour):
    """A dark aperture and contrasting voussoirs on its facade."""
    r = width / 2
    spring = base + height - r
    cheek = [(x + r * cos(i * tau / 16), spring + r * sin(i * tau / 16)) for i in range(9)]
    model.profile([(x - r, base), (x + r, base), *cheek], y - 0.03, y + 0.03, SHADOW)
    outer = r + 0.15
    for i in range(8):
        t0 = (i + 0.08) * tau / 16
        t1 = (i + 0.92) * tau / 16
        corners = [
            (x + r * cos(t0), spring + r * sin(t0)),
            (x + outer * cos(t0), spring + outer * sin(t0)),
            (x + outer * cos(t1), spring + outer * sin(t1)),
            (x + r * cos(t1), spring + r * sin(t1)),
        ]
        model.profile(corners, y - 0.11, y + 0.05, model.tint(colour))
    for side in (-1, 1):
        for j in range(2):
            h = (spring - base) / 2
            model.box((x + side * (r + 0.075), y - 0.055, base + (j + 0.5) * h),
                      (0.15, 0.16, h - 0.016), model.tint(colour), 0.022)


def sawmill(model):
    masonry_base(model, 0, 0.15, 3.93, 2.86, 0.24)
    for x in (-1.68, 1.68):
        for y in (-1.03, 1.23):
            model.box((x, y, 1.18), (0.23, 0.23, 1.97), WOOD_DARK, 0.046)
            model.beam((x, y, 1.40), (x * 0.76, y, 2.05), 0.16, TIMBER)
        model.beam((x, -1.15, 2.08), (x, 1.34, 2.08), 0.19, WOOD_DARK)
    for i in range(12):
        x = (i - 5.5) * 0.275
        model.box((x, 1.21, 1.18), (0.264, 0.13, 1.82), model.tint(TIMBER))
    roof(model, 0, 0.16, 4.13, 3.30, 2.14, 0.90, ROOF_ORANGE)
    # Log feed, table and large toothed saw visible beneath the eave.
    for x in (-1.31, 0.14):
        for y in (-1.56, -0.67):
            model.box((x, y, 0.62), (0.17, 0.18, 0.81), WOOD_DARK, 0.025)
    model.box((-0.58, -1.10, 1.00), (2.05, 1.10, 0.17), TIMBER, 0.046)
    teeth = []
    for i in range(16):
        for fraction, radius in ((0, 0.36), (0.46, 0.45), (0.66, 0.375)):
            angle = tau * (i + fraction) / 16
            teeth.append((-0.26 + radius * cos(angle), 1.17 + radius * sin(angle)))
    model.profile(teeth, -1.32, -1.24, shade(STONE, 0.85))
    model.cylinder((-0.26, -1.32, 1.17), 0.11, 0.075, BRASS, 8, axis=(0, 1, 0))
    log(model, -0.70, -1.59, 1.18, 2.30)
    woodpile(model, 1.10, -1.68, 0.19, 1.6)
    barrel(model, -1.57, 0.47, 0.24)


def stonemason(model):
    cottage(model, 3.26, 2.40, 2.12, 0.70, STONE, ROOF_TILE, y=0.32)
    arch(model, 0.31, -0.90, 0.29, 1.36, 1.52, shade(STONE, 1.16))
    for i in range(4):
        model.box((-1.21 + 0.07 * (i % 2), -0.89, 0.60 + i * 0.28),
                  (0.49, 0.11, 0.22), model.tint(ROCK), 0.023)
    model.box((0.84, -1.65, 0.16), (1.51, 0.97, 0.32), ROCK, 0.057)
    model.box((0.83, -1.65, 0.43), (1.35, 0.83, 0.25), shade(STONE, 1.18), 0.05)
    model.beam((0.43, -1.80, 0.58), (0.94, -1.52, 0.66), 0.063, TIMBER)
    model.box((0.99, -1.49, 0.67), (0.18, 0.22, 0.135), IRON, 0.026)
    for x, y, s in ((-1.56, -1.45, 0.48), (-0.94, -1.61, 0.51), (-1.33, -1.98, 0.40)):
        model.box((x, y, s * 0.38), (s, s * 0.88, s * 0.76), model.tint(STONE), 0.075, yaw=x)


def foundry(model):
    cottage(model, 3.46, 2.80, 2.16, 0.68, STONE_DARK, (0.40, 0.33, 0.30), y=0.28)
    chimney(model, -1.11, 0.82, 1.34, 4.32, 0.91, (0.57, 0.33, 0.26))
    for i in range(7):
        z = 2.66 + i * 0.215
        for x in (-1.30 + 0.09 * (i % 2), -0.98 + 0.09 * (i % 2)):
            model.box((x, 0.366, z), (0.25, 0.064, 0.16), model.tint((0.62, 0.38, 0.29)), 0.016)
    arch(model, -0.54, -1.14, 0.35, 1.39, 1.56, shade(ROOF_TILE, 0.74))
    model.box((-0.54, -1.188, 0.47), (1.21, 0.076, 0.21), (0.90, 0.31, 0.10))
    for i in range(5):
        model.box((-1.0 + i * 0.22, -1.23, 0.50 + 0.026 * (i % 2)),
                  (0.15, 0.07, 0.16), model.tint((0.96, 0.56, 0.19)), 0.026, yaw=0.25 * i)
    for x in (-1.32, 0.23):
        model.box((x, -1.43, 0.23), (0.19, 0.66, 0.29), STONE_DARK, 0.024)
    model.box((-0.54, -1.63, 0.17), (1.38, 1.01, 0.30), ROCK, 0.066)
    for i in range(6):
        model.box((0.84 + 0.40 * (i % 2), -1.33 - 0.26 * (i // 2), 0.10),
                  (0.35, 0.22, 0.20), model.tint(IRON), 0.036, yaw=i * 0.1)
    barrel(model, 1.36, -1.14)


def mill(model):
    model.cylinder((0, 0.15, 0.14), 1.40, 0.28, STONE_DARK, 12, top=1.36)
    model.cylinder((0, 0.15, 1.64), 1.32, 2.80, PLASTER, 12, top=1.11)
    model.cylinder((0, 0.15, 2.97), 1.23, 0.22, WOOD_DARK, 12)
    for i in range(5):
        r = 1.44 - i * 0.25
        model.cylinder((0, 0.15, 3.13 + i * 0.225), r, 0.29,
                       shade(ROOF_TILE, 0.95 + 0.04 * (i % 2)), 12, top=r - 0.26)
    model.cylinder((0, 0.15, 4.30), 0.13, 0.25, BRASS, 7, top=0.042)
    arch(model, 0, -1.15, 0.25, 0.67, 1.17, TIMBER)
    door(model, 0, -1.24, 0.27, 0.59, 0.90)
    # Four lattice sails, mounted to a hub and facing the town approach.
    hub_z = 2.93
    for n in range(4):
        angle = tau * n / 4 + 0.24
        radial = (cos(angle), sin(angle))
        tangent = (-radial[1], radial[0])

        def sail_point(along, across):
            return (radial[0] * along + tangent[0] * across,
                    hub_z + radial[1] * along + tangent[1] * across)

        outlines = ((0.80, 2.22, 0.08, 0.54), (0.32, 2.36, -0.052, 0.052))
        for i, (near, far, left, right) in enumerate(outlines):
            model.profile([sail_point(near, left), sail_point(far, left),
                           sail_point(far, right), sail_point(near, right)],
                          -1.69 if i else -1.66, -1.57, WOOD_DARK if i else CANVAS)
        for i in range(5):
            distance = 0.78 + 0.35 * i
            start, end = sail_point(distance, 0.06), sail_point(distance, 0.57)
            model.beam((start[0], -1.68, start[1]), (end[0], -1.68, end[1]), 0.054, TIMBER)
    model.cylinder((0, -1.42, hub_z), 0.22, 0.71, WOOD_DARK, 9, axis=(0, 1, 0))
    model.cylinder((0, -1.81, hub_z), 0.13, 0.14, BRASS, 8, axis=(0, 1, 0))
    barrel(model, 1.18, -0.95, radius=0.25)
    barrel(model, -1.34, -0.75, radius=0.29, height=0.65)


def watchtower(model):
    masonry_base(model, 0, 0, 2.15, 2.15, 0.36)
    model.box((0, 0, 2.14), (1.72, 1.72, 3.72), STONE, 0.10)
    for i in range(8):
        z = 0.57 + i * 0.44
        for x in (-0.86, 0.86):
            model.box((x, 0, z), (0.20, 1.82 - (i % 2) * 0.15, 0.14), model.tint(STONE),
                      0.028)
        for x in (-0.69, 0.59):
            model.box((x + (i % 2) * 0.11, -0.86, z),
                      (0.28, 0.13, 0.18), model.tint(ROCK), 0.026)
    door(model, 0, -0.88, 0.31, 0.61, 1.06)
    window(model, 0.01, -0.88, 2.49, 0.22, 0.65, STONE_DARK)
    for z, width in ((3.75, 1.92), (3.96, 2.25)):
        model.box((0, 0, z), (width, width, 0.24), STONE_DARK, 0.041)
    model.box((0, 0, 4.46), (1.30, 1.30, 0.96), SHADOW, 0.045)
    for x in (-0.91, 0.91):
        for y in (-0.91, 0.91):
            model.box((x, y, 4.50), (0.18, 0.18, 1.13), WOOD_DARK, 0.026)
            model.beam((x, y, 4.47), (x * 0.59, y, 5.03), 0.10, TIMBER)
    for side in (-1, 1):
        model.box((0, side * 0.91, 4.25), (1.97, 0.14, 0.37), TIMBER, 0.026)
        model.box((side * 0.91, 0, 4.25), (0.14, 1.97, 0.37), TIMBER, 0.026)
    roof(model, 0, 0, 2.60, 2.59, 5.04, 0.91, ROOF_TILE, columns=5)
    flagpole(model, 0, 0, 5.96, 0.98)


def barracks(model):
    cottage(model, 4.38, 2.93, 2.19, 0.91, PLASTER, ROOF_TILE, y=0.17)
    door(model, 0, -1.34, 0.31, 0.92, 1.55)
    for x in (-1.46, 1.46):
        window(model, x, -1.32, 1.32, 0.68, 0.58)
        model.beam((x + 0.31, -1.33, 0.54), (x + 0.67, -1.33, 1.87), 0.095, WOOD_DARK)
        model.beam((x - 0.31, -1.33, 0.54), (x - 0.67, -1.33, 1.87), 0.095, WOOD_DARK)
    model.box((0, -1.58, 0.14), (1.31, 0.62, 0.28), STONE, 0.055)
    roof(model, 0, -1.55, 1.52, 0.95, 1.99, 0.26, ROOF_TILE, columns=3, rows=2)
    for x in (-0.67, 0.67):
        model.box((x, -1.88, 1.10), (0.11, 0.11, 1.76), WOOD_DARK, 0.025)
    flagpole(model, 0, 0.17, 3.13)


def archery_range(model):
    masonry_base(model, 0, 0, 4.37, 3.88, 0.20)
    model.box((0, 0, 0.16), (4.10, 3.62, 0.12), (0.56, 0.43, 0.28), 0.04)
    for x in (-1.69, 0, 1.69):
        for y in (0.37, 1.55):
            model.box((x, y, 1.08), (0.17, 0.16, 1.76), WOOD_DARK, 0.031)
    roof(model, 0, 0.99, 4.04, 1.70, 2.02, 0.66, ROOF_ORANGE, columns=7, rows=3)
    for x in (-1.07, 1.07):
        target_butt(model, x, -0.51, 0.25)
    for x in (-2.0, 2.0):
        for y in (-1.67, -0.62, 0.42):
            model.box((x, y, 0.57), (0.14, 0.15, 0.73), TIMBER, 0.025)
        model.box((x, -0.63, 0.62), (0.14, 2.10, 0.12), WOOD_DARK)
    barrel(model, 1.62, 1.29, 0.22)


def military(model):
    masonry_base(model, 0, 0, 6.35, 5.85, 0.18)
    model.box((0, 0, 0.16), (6.12, 5.60, 0.12), (0.58, 0.44, 0.28), 0.04)
    # A flagged barracks overlooks the open training yard.
    cottage(model, 5.68, 1.90, 2.30, 0.91, y=1.67)
    door(model, 0, 0.69, 0.32, 0.94, 1.59)
    model.box((0, 0.42, 0.25), (1.34, 0.62, 0.22), STONE, 0.035)
    for x in (-1.98, 1.98):
        window(model, x, 0.67, 1.45, 0.77, 0.58)
    flagpole(model, 0, 1.67, 3.26)
    # Low rails keep the front entrances and the firing lanes legible.
    for side in (-1, 1):
        x = side * 2.95
        for y in (-2.65, -1.32, 0.02):
            model.box((x, y, 0.53), (0.16, 0.16, 0.68), TIMBER, 0.03)
        model.beam((x, -2.65, 0.59), (x, 0.02, 0.59), 0.11, WOOD_DARK)
    for x in (0.96, 2.17):
        target_butt(model, x, 0.02, 0.22, front_leg_depth=0.22)
        for y in (-2.36, -2.10):
            model.box((x, y, 0.224), (0.68, 0.08, 0.026), PLASTER)
    # Crossbars hold practice weapons and a shield beside the drill square.
    for x in (-2.52, -1.15):
        model.beam((x, -0.14, 0.22), (x, -0.14, 1.31), 0.13, TIMBER)
    for z in (0.54, 1.11):
        model.beam((-2.58, -0.14, z), (-1.09, -0.14, z), 0.12, WOOD_DARK)
    for x in (-2.40, -2.12, -1.84):
        model.beam((x, -0.46, 0.24), (x + 0.16, -0.25, 1.60), 0.052, TIMBER)
        model.beam((x + 0.16, -0.25, 1.60), (x + 0.19, -0.22, 1.83), 0.086, IRON, 0.035)
    model.cylinder((-1.35, -0.26, 0.92), 0.27, 0.11, STONE_DARK, 9, axis=(0, 1, 0))
    model.cylinder((-1.35, -0.34, 0.92), 0.095, 0.08, BRASS, 8, axis=(0, 1, 0))
    for x in (-2.40, -1.81, -1.22):
        model.box((x, -1.94, 0.23), (0.29, 0.29, 0.035), STONE, 0.012)


def siege_workshop(model):
    cottage(model, 4.52, 3.49, 2.65, 0.93, (0.58, 0.43, 0.29),
            (0.44, 0.37, 0.32), y=0.27)
    arch(model, 0, -1.50, 0.28, 1.98, 2.14, WOOD_DARK)
    for x in (-1.53, 1.53):
        model.beam((x - 0.33, -1.54, 0.49), (x + 0.33, -1.54, 2.36), 0.13, WOOD_DARK)
        model.beam((x + 0.33, -1.55, 0.49), (x - 0.33, -1.55, 2.36), 0.13, WOOD_DARK)
    model.beam((-0.65, -1.44, 2.47), (0.66, -2.16, 2.47), 0.21, TIMBER)
    model.beam((0.66, -1.44, 1.89), (0.66, -2.16, 2.47), 0.16, WOOD_DARK)
    for x in (-0.55, 0.55):
        model.box((x, -1.71, 0.40), (0.23, 1.19, 0.25), TIMBER, 0.037)
        model.cylinder((x * 1.18, -1.98, 0.36), 0.36, 0.17, WOOD_DARK, 10, axis=(1, 0, 0))
        model.cylinder((x * 1.36, -1.98, 0.36), 0.23, 0.11, TIMBER, 10, axis=(1, 0, 0))
    model.beam((0, -1.76, 0.48), (0, -1.51, 1.46), 0.17, WOOD_DARK)
    model.box((0, -1.51, 1.47), (0.62, 0.26, 0.15), TIMBER, 0.034)


def blacksmith(model):
    cottage(model, 2.89, 2.34, 1.99, 0.71, ROCK, ROOF_TILE, y=0.37)
    chimney(model, 0.84, 0.99, 1.26, 3.43, 0.63)
    roof(model, 0.02, -1.22, 2.97, 1.23, 1.67, 0.43, (0.53, 0.33, 0.23), columns=5, rows=3)
    for x in (-1.31, 1.36):
        model.box((x, -1.73, 0.87), (0.14, 0.14, 1.65), WOOD_DARK, 0.029)
    arch(model, 0.66, -0.82, 0.27, 0.73, 0.94, shade(ROOF_TILE, 0.80))
    model.box((0.66, -0.88, 0.39), (0.58, 0.06, 0.18), (0.91, 0.43, 0.17))
    model.cylinder((-0.52, -1.40, 0.28), 0.31, 0.56, WOOD_DARK, 8)
    model.box((-0.52, -1.40, 0.65), (0.31, 0.29, 0.23), IRON, 0.036)
    model.box((-0.52, -1.40, 0.80), (0.65, 0.31, 0.14), IRON, 0.035)
    model.cylinder((-0.86, -1.40, 0.79), 0.11, 0.28, IRON, 6,
                   top=0.045, axis=(-1, 0, 0))
    barrel(model, 1.12, -0.92)


def market(model):
    masonry_base(model, 0, 0, 3.99, 3.78, 0.20)
    for x in (-1.72, 0, 1.72):
        for y in (-1.49, 0.44, 1.48):
            model.box((x, y, 1.15), (0.13, 0.13, 1.90), WOOD_DARK, 0.024)
    roof(model, 0, 0.76, 3.83, 2.06, 2.15, 0.51, ROOF_TILE, columns=7, rows=3)
    canvas_red = (0.69, 0.29, 0.21)
    for i in range(10):
        x = (i - 4.5) * 0.37
        model.box((x, -0.59, 1.99), (0.37, 2.06, 0.06), CANVAS if i % 2 else canvas_red, pitch=0.22)
        model.box((x, -1.60, 1.70), (0.365, 0.06, 0.19), CANVAS if i % 2 else canvas_red, 0.018)
    for x in (-0.91, 0.91):
        model.box((x, -0.93, 0.63), (1.48, 0.68, 0.73), WOOD_DARK, 0.039)
        model.box((x, -0.93, 1.02), (1.57, 0.75, 0.16), TIMBER, 0.036)
        for i in range(4):
            cx = x + (i - 1.5) * 0.31
            model.box((cx, -0.93, 1.15), (0.27, 0.50, 0.16),
                      model.tint(WHEAT if i % 2 else (0.54, 0.33, 0.26)), 0.039)
    barrel(model, -1.31, 0.89, 0.20)
    barrel(model, 1.33, 0.95, 0.20)
    flagpole(model, 0, 0.76, 2.71, 0.72)


def embassy(model):
    cottage(model, 3.62, 2.74, 2.57, 0.89, shade(PLASTER, 1.02),
            (0.38, 0.48, 0.59), y=0.32)
    masonry_base(model, 0, -1.20, 2.21, 1.53, 0.36)
    arch(model, 0, -1.08, 0.36, 0.82, 1.67, shade(STONE, 1.18))
    for x in (-0.96, 0.96):
        model.cylinder((x, -1.68, 1.24), 0.105, 1.76, PLASTER, 8, top=0.087)
        for z in (0.43, 2.06):
            model.box((x, -1.68, z), (0.28, 0.30, 0.14), STONE, 0.028)
    model.box((0, -1.42, 2.21), (2.34, 1.03, 0.17), STONE, 0.043)
    roof(model, 0, -1.43, 2.43, 1.10, 2.30, 0.40, (0.38, 0.48, 0.59), columns=5, rows=3)
    for x in (-1.25, 1.25):
        window(model, x, -1.070, 1.40, 0.53, 0.85, STONE_DARK)
    flagpole(model, 0, 0.32, 3.49)


def storehouse(model):
    cottage(model, 3.88, 3.02, 2.45, 0.86, (0.63, 0.47, 0.32), ROOF_ORANGE, y=0.19)
    for i in range(14):
        x = (i - 6.5) * 0.267
        model.box((x, -1.336, 1.36), (0.251, 0.08, 1.79), model.tint(TIMBER, 0.15), 0)
    door(model, 0, -1.40, 0.29, 1.33, 1.47)
    model.box((0, -1.53, 0.15), (1.58, 0.69, 0.29), STONE, 0.053)
    window(model, 0, -1.40, 2.01, 0.61, 0.34, WOOD_DARK)
    model.beam((0, -1.19, 2.34), (0, -1.99, 2.42), 0.14, TIMBER)
    model.cylinder((0, -1.96, 2.27), 0.12, 0.12, WOOD_DARK, 8, axis=(1, 0, 0))
    model.cylinder((0, -1.97, 1.86), 0.023, 0.77, BRASS, 5)
    barrel(model, -1.49, -1.66, radius=0.26)
    barrel(model, -1.84, -1.48, radius=0.24)
    for z in (0.20, 0.52):
        model.box((1.44, -1.68, z), (0.54, 0.49, 0.38), model.tint(TIMBER), 0.057, yaw=z)
