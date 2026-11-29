extends Node
## Autoloaded as `Game`. Owns the towns, the road graph and the world clock,
## ticks the economy in real time and tells the scenes what changed.

signal resources_changed(town_id: String)
signal build_started(town_id: String, target: String)
signal build_finished(town_id: String, target: String, new_level: int)
signal unit_deserted(town_id: String, unit_id: String)
signal speed_changed(speed: float)
signal training_finished(town_id: String, unit_id: String, count: int)
signal research_finished(town_id: String, line: String, tier: int)
signal event_logged(text: String)

const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
const PLAYER_TOWN := "player"

var towns: Dictionary = {}
var town_order: Array[String] = []
var roads: RoadGraph
## Seconds of game time since the match started.
var clock: float = 0.0
var speed: float = 1.0
var paused: bool = false
var rng := RandomNumberGenerator.new()
## Most recent event log lines, oldest first.
var events: Array[String] = []


func _ready() -> void:
	new_game()


func new_game(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	clock = 0.0
	events.clear()
	towns.clear()
	town_order.clear()
	roads = RoadGraph.from_dict(Defs.map)
	for t: Dictionary in Defs.map.get("towns", []):
		var town := Town.create_start(t["id"], t["name"], t["owner"], Color(t["color"]), bool(t.get("capital", true)))
		towns[town.id] = town
		town_order.append(town.id)


func town(id: String) -> Town:
	return towns.get(id)


func player_town() -> Town:
	return town(PLAYER_TOWN)


func owner_name(owner: String) -> String:
	return String(Defs.map.get("owners", {}).get(owner, owner))


func set_speed(value: float) -> void:
	speed = value
	speed_changed.emit(speed)


func request_upgrade(town_id: String, target: String) -> bool:
	var t: Town = town(town_id)
	if t == null or not t.start_upgrade(target):
		return false
	build_started.emit(town_id, target)
	resources_changed.emit(town_id)
	return true


func request_training(town_id: String, unit_id: String, count: int) -> bool:
	var t: Town = town(town_id)
	if t == null or not Military.queue_training(t, unit_id, count):
		return false
	resources_changed.emit(town_id)
	return true


func cancel_training(town_id: String, building_id: String, index: int) -> bool:
	var t: Town = town(town_id)
	if t == null or not Military.cancel_training(t, building_id, index):
		return false
	resources_changed.emit(town_id)
	return true


func request_research(town_id: String, line: String) -> bool:
	var t: Town = town(town_id)
	if t == null or not Military.start_research(t, line):
		return false
	resources_changed.emit(town_id)
	return true


func _process(delta: float) -> void:
	if not paused:
		step(delta * speed)


## Advances the world by dt seconds of game time.
func step(dt: float) -> void:
	clock += dt
	for id: String in town_order:
		var t: Town = towns[id]
		for u: String in Economy.tick(t, dt, rng):
			unit_deserted.emit(id, u)
		for entry: Dictionary in t.advance_queue(dt):
			build_finished.emit(id, entry["target"], int(entry["to_level"]))
		for done: Dictionary in Military.advance_training(t, dt):
			training_finished.emit(id, done["unit"], int(done["count"]))
			if t.owner == "player":
				log_event("Training complete: %d %s" % [int(done["count"]), Defs.unit(done["unit"])["name"]])
		for r: Dictionary in Military.advance_research(t, dt):
			research_finished.emit(id, r["line"], int(r["to_tier"]))
			if t.owner == "player":
				log_event("Research complete: %s tier %d" % [Defs.research["names"][r["line"]], int(r["to_tier"])])
		resources_changed.emit(id)


func log_event(text: String) -> void:
	var line: String = "[%s] %s" % [format_clock(clock), text]
	events.append(line)
	if events.size() > 50:
		events.remove_at(0)
	event_logged.emit(line)


static func format_clock(seconds: float) -> String:
	var s: int = int(seconds)
	return "%02d:%02d" % [s / 60, s % 60]
