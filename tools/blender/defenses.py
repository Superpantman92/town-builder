"""Modular stone spans and interchangeable gate and breach states."""

from geometry import BRASS, IRON, ROCK, SHADOW, STONE, STONE_DARK, TIMBER, WOOD_DARK, shade


def wall_segment_t1(model):
    for i in range(11):
        x = (i - 5) * 0.453
        h = 2.55 + model.rng.uniform(-0.14, 0.06)
        model.profile([(x - 0.23, 0), (x + 0.23, 0), (x + 0.23, h),
                       (x - 0.02, h + 0.30), (x - 0.23, h)],
                      -0.24, 0.24, model.tint(TIMBER, 0.21))
    for z in (0.68, 1.94):
        model.box((0, 0, z), (5, 0.63, 0.19), WOOD_DARK, 0.025)
    for x in (-2.32, 0, 2.32):
        model.beam((x, 0.63, 0.1), (x, 0.27, 1.93), 0.18, TIMBER)


def wall_tower_t1(model):
    for x in (-0.89, 0.89):
        for y in (-0.89, 0.89):
            model.box((x, y, 2.30), (0.25, 0.25, 4.60), WOOD_DARK, 0.04)
        model.beam((x, -0.85, 0.46), (x, 0.85, 3.33), 0.19, TIMBER)
    model.box((0, 0, 3.43), (2.4, 2.4, 0.24), WOOD_DARK, 0.035)
    for y in (-1.08, 1.08):
        model.box((0, y, 3.88), (2.43, 0.19, 0.73), TIMBER, 0.03)
    for x in (-1.08, 1.08):
        model.box((x, 0, 3.88), (0.19, 2.11, 0.73), TIMBER, 0.03)
    model.box((0, 0, 4.59), (2.57, 2.57, 0.22), WOOD_DARK, 0.05)


def wall_gate_t1(model):
    for i in range(8):
        x = (i - 3.5) * 0.328
        h = 2.8 if i in (0, 7) else 2.58 + (i % 2) * 0.08
        model.box((x, 0, h / 2), (0.325, 0.27, h), model.tint(TIMBER, 0.18), 0.025)
    for side in (-1, 1):
        for z in (0.54, 2.11):
            model.box((side * 0.65, 0, z), (1.27, 0.39, 0.16), WOOD_DARK, 0.024)
        model.beam((side * 1.22, -0.17, 0.63), (side * 0.14, -0.17, 2.17), 0.13, WOOD_DARK)


def wall_segment_t2(model):
    model.box((0, 0, 1.43), (5.0, 1.10, 2.86), STONE_DARK, 0.045)
    for row in range(5):
        count = 5 + row % 2
        width = 4.98 / count
        for i in range(count):
            x = (i + 0.5) * width - 2.49
            model.box((x, 0, 0.29 + row * 0.50), (width - 0.025, 1.2, 0.47),
                      model.tint(STONE, 0.17))
    model.box((0, 0, 2.76), (5.0, 1.32, 0.28), ROCK, 0.046)


def wall_tower_t2(model):
    wall_tower(model)
    for x in (-0.47, 0.47):
        model.box((x, 1.21, 3.16), (0.14, 0.065, 0.65), SHADOW)


def wall_gate_t2(model):
    wall_gate(model)


def wall_segment_t3(model):
    wall_segment_t2(model)
    for x in (-1.67, 0, 1.67):
        model.box((x, 0, 3.21), (0.99, 1.23, 0.71), STONE, 0.052)
        model.box((x, 0, 3.56), (1.08, 1.32, 0.16), ROCK, 0.035)
    for x in (-2.0, 0, 2.0):
        model.box((x, -0.59, 1.52), (0.30, 0.24, 2.48), STONE, 0.043)


def wall_tower_t3(model):
    wall_tower_t2(model)
    for along in (-1.07, 0, 1.07):
        for side in (-1.15, 1.15):
            model.box((along, side, 4.94), (0.56, 0.48, 0.58), STONE)
    for x in (-1.15, 1.15):
        model.box((x, 0, 4.94), (0.49, 0.57, 0.58), STONE)


def wall_gate_t3(model):
    wall_gate(model)
    for x in (-1.24, -0.09, 0.09, 1.24):
        model.box((x, -0.208, 1.4), (0.108, 0.076, 2.76), IRON)
    for z in (0.93, 1.67, 2.45):
        model.box((0, -0.222, z), (2.48, 0.076, 0.10), IRON)
    for x in (-0.65, 0.65):
        model.profile([(x - 0.22, 1.54), (x, 1.33), (x + 0.22, 1.54),
                       (x + 0.22, 1.96), (x - 0.22, 1.96)], -0.27, -0.23, BRASS)


def wall_segment(model):
    # Nominal dimensions match the Godot wall span helper.
    model.box((0, 0, 1.42), (5.0, 1.08, 2.84), STONE_DARK, 0.052)
    model.box((0, 0, 0.21), (4.98, 1.30, 0.42), ROCK, 0.048)
    model.box((0, 0, 2.76), (4.99, 1.36, 0.28), STONE, 0.049)
    for side in (-1, 1):
        for row in range(4):
            count = 5 + row % 2
            for i in range(count):
                width = 4.94 / count
                x = (i + 0.5) * width - 2.47
                model.box((x, side * 0.54, 0.67 + row * 0.51),
                          (width - 0.026, 0.13, 0.475), model.tint(STONE, 0.14))
        model.box((0, side * 0.62, 2.52), (4.99, 0.14, 0.12), ROCK)
    for x in (-1.25, 1.25):
        model.box((x, 0, 3.15), (1.11, 1.20, 0.60), STONE, 0.061)
        model.box((x, 0, 3.44), (1.23, 1.32, 0.15), ROCK, 0.035)


def wall_tower(model):
    """Square pier shared by gatehouses and the corners of stone walls."""
    model.box((0, 0, 2.08), (2.40, 2.40, 4.16), STONE, 0.074)
    model.box((0, 0, 0.18), (2.57, 2.57, 0.36), ROCK, 0.040)
    for i in range(8):
        z = 0.57 + i * 0.45
        width = 0.41 if i % 2 else 0.31
        offset = 1.23 - width / 2
        for x, y in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
            model.box((x * offset, y * offset, z), (width, width, 0.381),
                      model.tint(ROCK, 0.12))
    for x in (-0.69, 0.69):
        for z in (0.73, 1.66, 3.13):
            model.box((x, -1.195, z), (0.43, 0.12, 0.25), model.tint(STONE_DARK, 0.17))
    model.box((0, -1.21, 2.67), (0.21, 0.08, 0.69), SHADOW)
    model.box((0, -1.24, 2.31), (0.37, 0.21, 0.105), ROCK)
    model.box((0, 0, 4.06), (2.60, 2.60, 0.22), STONE_DARK, 0.040)
    model.box((0, 0, 4.38), (2.76, 2.76, 0.40), ROCK, 0.058)
    model.box((0, 0, 4.61), (2.81, 2.81, 0.18), STONE, 0.035)


def wall_gate(model):
    # A 2.6 m wide by 2.8 m high pair of doors.
    model.box((0, 0.03, 1.4), (2.6, 0.24, 2.8), WOOD_DARK, 0.034)
    for side in (-1, 1):
        for i in range(5):
            x = side * (0.144 + i * 0.245)
            model.box((x, -0.110, 1.385), (0.227, 0.09, 2.73), model.tint(TIMBER, 0.19))
        for height in (0.51, 2.07):
            model.box((side * 0.65, -0.173, height), (1.23, 0.078, 0.17), IRON, 0.02)
            for distance in (0.28, 0.65, 1.10):
                model.cylinder((side * distance, -0.225, height), 0.048, 0.033,
                               STONE_DARK, 7, axis=(0, 1, 0))
        model.beam((side * 1.23, -0.171, 0.69), (side * 0.13, -0.171, 1.90), 0.12, WOOD_DARK)
        model.box((side * 0.25, -0.171, 1.23), (0.12, 0.08, 0.37), IRON)
        model.cylinder((side * 0.25, -0.233, 1.27), 0.065, 0.041,
                       BRASS, 9, axis=(0, 1, 0))
    model.box((0, -0.183, 2.67), (2.52, 0.09, 0.12), WOOD_DARK)


def wall_gate_broken(model):
    # Jagged timber remains at the hinges, leaving the centre open.
    for side in (-1, 1):
        for i in range(3):
            x = side * (1.17 - i * 0.20)
            h = (2.30 - i * 0.61) * (1.0 if side == -1 else 0.73)
            corners = [(x - 0.13, 0), (x + 0.12, 0), (x + 0.104, h * 0.69),
                       (x + 0.036, h), (x - 0.11, h * 0.76)]
            model.profile(corners, -0.15, 0.09, model.tint(TIMBER, 0.19))
        model.box((side * 1.01, -0.185, 0.51), (0.55, 0.08, 0.14), IRON, 0.022)
        for x in (0.83, 1.13):
            model.cylinder((side * x, -0.238, 0.51), 0.046, 0.033, STONE_DARK, 7, axis=(0, 1, 0))
    for x, y, angle, length in ((-0.55, -0.69, -0.37, 1.62), (0.13, -0.94, 0.76, 1.79),
                                (0.55, -0.28, 0.45, 1.46), (0.48, -1.26, -0.92, 1.56),
                                (-0.88, -1.52, -0.91, 0.89)):
        model.box((x, y, 0.12), (0.23, length, 0.22), model.tint(TIMBER, 0.22), 0.032, yaw=angle)
        model.box((x, y, 0.24), (0.23, 0.098, 0.041), IRON, yaw=angle)
    model.box((0.06, -0.33, 0.093), (0.15, 0.87, 0.18), WOOD_DARK, 0.023, yaw=0.99)


def wall_breach(model):
    for sign in (-1, 1):
        for tier, width in enumerate((1.47, 1.17, 0.83, 0.52)):
            x = sign * (2.44 - width / 2)
            model.box((x, 0.02, 0.20 + 0.31 * tier), (width, 1.14, 0.40),
                      model.tint(STONE, 0.14), 0.055, yaw=sign * tier * 0.06)
    for i in range(12):
        x = model.rng.uniform(-2.08, 2.08)
        y = model.rng.uniform(-1.36, 1.29)
        size = model.rng.uniform(0.22, 0.66)
        model.box((x, y, size * 0.29), (size, size * 0.83, size * 0.58),
                  model.tint(ROCK, 0.23), 0.062 if i % 2 else 0.0,
                  yaw=model.rng.uniform(-1.0, 1.0))
    for sign in (-1, 1):
        model.box((sign * 1.13, -0.91, 0.23), (0.77, 0.57, 0.37),
                  model.tint(STONE), 0.056, yaw=sign * 0.51)
    model.box((0.38, -0.32, 0.08), (1.22, 0.20, 0.16), shade(WOOD_DARK, 0.9), yaw=-0.55)
