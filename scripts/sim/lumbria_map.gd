@tool
class_name LumbriaMap
extends RefCounted
## Positions are at ground level. Facing is the yaw of each site's local +Z gate.

const WORLD_CENTRE: Vector3 = Vector3(0.0, 0.0, 85.0)
const GROUND_HEIGHT: float = 2.2
const BANK_POSITION: Vector3 = WORLD_CENTRE + Vector3.UP * GROUND_HEIGHT
const TOWN_RING_RADIUS: float = 85.0
const SITE_CLEARING_RADIUS: float = 32.0
const SITE_ANGLE: float = TAU / 7.0

const TOWN_SITES: Array[Dictionary] = [
	{"name": "Player", "position": Vector3(0.0, GROUND_HEIGHT, 0.0), "facing": 0.0},
	{"name": "Brackenmoor", "position": BANK_POSITION + TOWN_RING_RADIUS * Vector3(
		sin(SITE_ANGLE), 0.0, -cos(SITE_ANGLE)), "facing": -SITE_ANGLE},
	{"name": "Highcairn", "position": BANK_POSITION + TOWN_RING_RADIUS * Vector3(
		sin(2.0 * SITE_ANGLE), 0.0, -cos(2.0 * SITE_ANGLE)), "facing": -2.0 * SITE_ANGLE},
	{"name": "Wyndlemere", "position": BANK_POSITION + TOWN_RING_RADIUS * Vector3(
		sin(3.0 * SITE_ANGLE), 0.0, -cos(3.0 * SITE_ANGLE)), "facing": -3.0 * SITE_ANGLE},
	{"name": "Fernhollow", "position": BANK_POSITION + TOWN_RING_RADIUS * Vector3(
		sin(4.0 * SITE_ANGLE), 0.0, -cos(4.0 * SITE_ANGLE)), "facing": -4.0 * SITE_ANGLE},
	{"name": "Stonebridge", "position": BANK_POSITION + TOWN_RING_RADIUS * Vector3(
		sin(5.0 * SITE_ANGLE), 0.0, -cos(5.0 * SITE_ANGLE)), "facing": -5.0 * SITE_ANGLE},
	{"name": "Corrowick", "position": BANK_POSITION + TOWN_RING_RADIUS * Vector3(
		sin(6.0 * SITE_ANGLE), 0.0, -cos(6.0 * SITE_ANGLE)), "facing": -6.0 * SITE_ANGLE},
]
