"""Marching figures and their standard, with neutral values for owner tints."""

from math import cos, sin, tau

from geometry import shade


CLOTH = (0.78, 0.77, 0.73)
LEATHER = (0.49, 0.43, 0.38)
CHAIN = (0.58, 0.58, 0.57)
STEEL = (0.81, 0.81, 0.78)
FACE = (0.89, 0.81, 0.70)
TRIM = (0.92, 0.88, 0.77)


def soldier(model, coat, helmet):
    for x, y in ((-0.14, -0.06), (0.14, 0.065)):
        model.box((x, y - 0.035, 0.075), (0.214, 0.33, 0.15), LEATHER, 0.023)
        model.box((x, y, 0.33), (0.159, 0.22, 0.48), CHAIN if helmet else LEATHER)
        model.box((x, y, 0.43), (0.17, 0.23, 0.18), shade(LEATHER, 1.12))
    model.box((0, 0, 0.79), (0.50, 0.36, 0.54), coat, 0.052)
    model.box((0, -0.006, 0.64), (0.49, 0.37, 0.095), LEATHER)
    model.box((0.03, -0.202, 0.65), (0.125, 0.051, 0.099), TRIM)
    for hand in (-1, 1):
        model.beam((hand * 0.25, 0.02, 0.97), (hand * 0.36, -0.13, 0.81), 0.151, coat)
        model.beam((hand * 0.36, -0.13, 0.81), (hand * 0.37, -0.27, 0.93), 0.111, LEATHER)
        model.box((hand * 0.37, -0.279, 0.94), (0.13, 0.13, 0.121), FACE)
    model.box((0, 0, 1.17), (0.24, 0.23, 0.27), FACE, 0.037)
    if helmet:
        model.cylinder((0, 0, 1.327), 0.177, 0.135, STEEL, 8, top=0.135)
        model.cylinder((0, 0, 1.393), 0.136, 0.11, CHAIN, 8, top=0.022)
        model.box((0, -0.122, 1.238), (0.06, 0.039, 0.165), STEEL)
    else:
        model.cylinder((0, 0.025, 1.315), 0.171, 0.125, LEATHER, 8, top=0.129)
        model.box((0, -0.145, 1.275), (0.238, 0.15, 0.035), shade(LEATHER, 1.22))


def footman(model):
    soldier(model, CLOTH, True)
    # Heater shield and a short sword produce distinct silhouettes at map scale.
    shield = [(0.39, 0.54), (0.66, 0.74), (0.67, 1.18), (0.11, 1.18), (0.12, 0.74)]
    model.profile(shield, -0.344, -0.25, CHAIN)
    inset = [(0.39 + (x - 0.39) * 0.86, 0.90 + (z - 0.90) * 0.86) for x, z in shield]
    model.profile(inset, -0.359, -0.331, CLOTH)
    model.box((0.39, -0.367, 0.94), (0.08, 0.039, 0.40), TRIM)
    model.box((0.39, -0.367, 0.97), (0.40, 0.039, 0.08), TRIM)
    model.profile([(-0.51, 1.03), (-0.34, 1.08), (-0.48, 1.62), (-0.64, 1.77), (-0.67, 1.56)],
                  -0.29, -0.22, STEEL)
    model.box((-0.399, -0.256, 1.04), (0.24, 0.081, 0.068), TRIM)
    model.box((-0.364, -0.274, 0.87), (0.09, 0.10, 0.07), LEATHER)


def spearman(model):
    soldier(model, CLOTH, True)
    model.beam((-0.14, -0.28, 0.11), (-0.69, -0.28, 2.08), 0.072, LEATHER)
    model.profile([(-0.73, 2.05), (-0.65, 2.03), (-0.62, 2.18),
                   (-0.79, 2.46), (-0.83, 2.18)], -0.322, -0.24, STEEL)
    model.box((-0.68, -0.28, 2.03), (0.115, 0.095, 0.084), CHAIN)
    for radius, depth, y, colour in ((0.304, 0.090, -0.28, CHAIN),
                                     (0.260, 0.041, -0.334, CLOTH),
                                     (0.095, 0.065, -0.366, STEEL)):
        model.cylinder((0.38, y, 0.91), radius, depth, colour, 10, axis=(0, 1, 0))


def slinger(model):
    soldier(model, (0.90, 0.88, 0.82), False)
    model.box((0.29, 0.10, 0.59), (0.24, 0.26, 0.28), LEATHER, 0.035)
    model.box((0.29, 0.10, 0.73), (0.23, 0.27, 0.065), TRIM)
    model.cylinder((0.31, 0.15, 0.79), 0.051, 0.071, CHAIN, 5, top=0.035)
    # Two cords reach from the throwing hand to a loaded leather cradle.
    hand = (-0.37, -0.29, 0.95)
    model.beam(hand, (-0.73, -0.33, 1.38), 0.047, LEATHER)
    model.beam(hand, (-0.92, -0.33, 1.26), 0.047, TRIM)
    model.beam((-0.92, -0.33, 1.26), (-0.73, -0.33, 1.38), 0.093, LEATHER)
    model.cylinder((-0.81, -0.33, 1.37), 0.075, 0.085, CHAIN, 6, top=0.050)


def bowman(model):
    soldier(model, CLOTH, False)
    bow = [
        (-0.41, -0.30, 0.18), (-0.65, -0.30, 0.40), (-0.75, -0.30, 0.67),
        (-0.76, -0.30, 0.95), (-0.65, -0.30, 1.27), (-0.41, -0.30, 1.60),
    ]
    for start, end in zip(bow, bow[1:]):
        model.beam(start, end, 0.073, TRIM)
    model.beam(bow[0], bow[-1], 0.020, CHAIN)
    model.beam((-0.64, -0.30, 0.94), (0.19, -0.30, 0.94), 0.027, TRIM)
    model.cylinder((0.15, 0.232, 0.96), 0.105, 0.56, LEATHER, 7)
    for i in range(4):
        x = 0.15 + 0.054 * cos(i * tau / 4)
        y = 0.23 + 0.054 * sin(i * tau / 4)
        z = 1.27 + 0.03 * i
        model.cylinder((x, y, z), 0.018, 0.26, TRIM, 4)
        model.box((x, y, z + 0.11), (0.028, 0.074, 0.10), STEEL)


def army_banner(model):
    model.cylinder((0, 0, 1.53), 0.078, 3.06, LEATHER, 7)
    model.cylinder((0, 0, 3.10), 0.103, 0.20, TRIM, 7, top=0.027)
    model.cylinder((0, 0, 0.095), 0.12, 0.19, CHAIN, 7, top=0.095)
    # Angular swallowtail, broad enough to read on the strategic token.
    model.profile([(0.04, 1.95), (1.56, 1.98), (1.34, 2.36),
                   (1.56, 2.73), (0.04, 2.83)], -0.068, 0.052, CLOTH)
    for side in (-1, 1):
        model.beam((0.10, side * 0.068, 2.76), (1.43, side * 0.068, 2.68), 0.061, TRIM)
        model.beam((0.10, side * 0.068, 2.03), (1.43, side * 0.068, 2.05), 0.061, TRIM)
        model.box((0.60, side * 0.077, 2.40), (0.27, 0.038, 0.29), TRIM)
    for z in (1.99, 2.22, 2.54, 2.79):
        model.cylinder((0, 0, z), 0.101, 0.084, CHAIN, 7)
