class_name TradeRoads
extends RefCounted
## Issue #202 living trade roads: caravans, escorts, ambushes, embargoes.
##
## A market fill between two towns no longer lands in the buyer's store at
## once. The seller loads one or more caravans that walk the road graph to the
## buyer (the buyer's gold has already been paid; the Bank stays instant).
## The buyer's route preference picks the fastest or the safest route; main
## roads are slower but safer, forest tracks and passes are quick but
## ambush-prone. Hostile lords ambush caravans in the land they hold or watch,
## raiding armies and bandit warbands waylay the caravans they meet, and an
## escort drawn from the buyer's garrison may beat them off. Lords may declare
## embargoes (no caravans of the target through their land, no trade between
## them) or sign trade pacts (a `Treaties` kind: safe passage + toll share).
##
## Game owns one TradeRoads (`Game.trade_roads`). Tuning: data/trade_roads.json.
## Caravans are plain dictionaries so SaveGame stores them as they are:
##   {"id", "owner", "buyer", "seller", "seller_owner", "resource", "units",
##    "gold", "path", "edge", "into", "escort", "escort_town", "pref",
##    "started", "tolled"}

const PATH := "res://data/trade_roads.json"
const SAFE := "safe"
const FAST := "fast"

static var _cfg: Dictionary = {}

var caravans: Array[Dictionary] = []
## [{"by", "against", "started", "until"}]
var embargoes: Array[Dictionary] = []
## owner -> "safe" | "fast"
var route_pref: Dictionary = {}
## owner -> escort units wanted per caravan (0..max_units)
var escort_pref: Dictionary = {}
## "sent", "delivered", "ambushed", "repelled", "gold_lost", "units_lost",
## "units_sent", "units_delivered", "tolls", "toll_gold", "embargoes",
## "trade_pacts", "escort_lost", "army_ambushes", "land_ambushes",
## "bandit_ambushes", "skipped_embargo", "by_route": {type: n}
var stats: Dictionary = {}
var rng := RandomNumberGenerator.new()
var _next_id: int = 1
## Tests: no random land ambushes and no army ambushes.
var ambush_off_for_tests: bool = false
var _check_left: float = 0.0
## army id -> clock it may ambush again.
var army_cooldown: Dictionary = {}
## owner -> clock of its next embargo check.
var next_embargo_check: Dictionary = {}
## owner -> clock of its next trade-pact proposal check.
var next_pact_check: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f: FileAccess = FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cfg = d
	return _cfg


static func num(key: String, fallback: float = 0.0) -> float:
	return float(cfg().get(key, fallback))


static func sub(section: String, key: String, fallback: float = 0.0) -> float:
	return float((cfg().get(section, {}) as Dictionary).get(key, fallback))


static func route_cfg(type: String) -> Dictionary:
	var routes: Dictionary = cfg().get("routes", {})
	return routes.get(type, routes.get("road", {"speed": 1.0, "risk": 1.0}))


func reset(seed_value: int) -> void:
	caravans.clear()
	embargoes.clear()
	route_pref.clear()
	escort_pref.clear()
	army_cooldown.clear()
	next_embargo_check.clear()
	next_pact_check.clear()
	stats = {}
	_next_id = 1
	_check_left = 0.0
	ambush_off_for_tests = false
	rng.seed = seed_value * 13 + 202


func enabled() -> bool:
	return bool(cfg().get("enabled", true))


func bump(key: String, by: float = 1.0) -> void:
	stats[key] = float(stats.get(key, 0.0)) + by


# --- preferences ---------------------------------------------------------------

func pref_of(owner: String) -> String:
	if route_pref.has(owner):
		return String(route_pref[owner])
	return String((cfg().get("route_pref_defaults", {}) as Dictionary).get(owner, SAFE))


func set_pref(owner: String, pref: String) -> void:
	route_pref[owner] = FAST if pref == FAST else SAFE


func escort_of(owner: String) -> int:
	if escort_pref.has(owner):
		return int(escort_pref[owner])
	return int((cfg().get("escort", {}) as Dictionary).get("defaults", {}).get(owner, 0))


func set_escort(owner: String, units: int) -> void:
	escort_pref[owner] = clampi(units, 0, int(sub("escort", "max_units", 6)))


# --- territory, embargoes, pacts ---------------------------------------------------

## Owner whose land a road node lies in: the owner of the nearest town or fort
## within `territory_radius`, else "" (the Exchange and open country).
func node_owner(node: String) -> String:
	var roads: RoadGraph = Game.roads
	if roads == null or not roads.nodes.has(node):
		return ""
	var kind: String = String(roads.nodes[node]["kind"])
	if kind == "exchange":
		return ""
	var s: Town = Game.site(node)
	if s != null:
		return s.owner
	var at: Vector3 = roads.position_of(node)
	var best: float = num("territory_radius", 52.0)
	var out: String = ""
	for id: String in Game.town_order:
		var d: float = roads.position_of(id).distance_to(at) if roads.nodes.has(id) else INF
		if d < best:
			best = d
			out = (Game.towns[id] as Town).owner
	for id: String in Game.forts:
		var d: float = roads.position_of(id).distance_to(at) if roads.nodes.has(id) else INF
		if d < best:
			best = d
			out = (Game.forts[id] as Town).owner
	return out


func embargo(by: String, against: String) -> Dictionary:
	for e: Dictionary in embargoes:
		if String(e["by"]) == by and String(e["against"]) == against:
			return e
	return {}


## True when either lord has an embargo on the other: no trade between them.
func embargoed(a: String, b: String) -> bool:
	return a != b and (not embargo(a, b).is_empty() or not embargo(b, a).is_empty())


func embargoes_on(against: String) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in embargoes:
		if String(e["against"]) == against:
			out.append(String(e["by"]))
	return out


static func pact(a: String, b: String) -> bool:
	return a != b and Game.treaties.has(a, b, "trade_pact")


## Lords who leave `owner`'s caravans alone: itself, allies, peace and pacts.
static func friendly(owner: String, other: String) -> bool:
	if other == "" or other == owner or other == "neutral":
		return true
	if other == "bandits":
		return false
	return Game.at_peace(owner, other) or pact(owner, other)


func block_reason(by: String, against: String) -> String:
	if by == against or Game._first_town_of(by) == null or Game._first_town_of(against) == null:
		return "No such lord"
	if not embargo(by, against).is_empty():
		return "Embargo already in force"
	if pact(by, against):
		return "You have a trade pact with %s" % Game.owner_name(against)
	if Game.diplomacy.allied(by, against):
		return "You are allied with %s" % Game.owner_name(against)
	return ""


func declare(by: String, against: String, clock: float) -> Dictionary:
	if block_reason(by, against) != "":
		return {}
	var e: Dictionary = {"by": by, "against": against, "started": clock,
		"until": clock + sub("embargo", "duration_s", 360.0)}
	embargoes.append(e)
	bump("embargoes")
	# Caravans of the target already inside the land turn into lost cargo? No:
	# they finish; only new routes avoid it.
	return e


func lift(by: String, against: String) -> bool:
	var e: Dictionary = embargo(by, against)
	if e.is_empty():
		return false
	embargoes.erase(e)
	return true


# --- routing -----------------------------------------------------------------

func _route_type(a: String, b: String) -> String:
	return String(Game.roads.routes.get(RoadGraph.edge_key(a, b), "road"))


func _edge_time(a: String, b: String) -> float:
	var speed: float = num("caravan_speed", 2.4) * float(route_cfg(_route_type(a, b)).get("speed", 1.0))
	return Game.roads.edge_length(a, b) / maxf(0.05, speed)


func _caravan_speed_mult(c: Dictionary) -> float:
	return 1.0 + Game.town_life.edict_value(String(c["owner"]), "caravan_speed")


## Ambush chance when a caravan of `owner` (bought from `seller_owner`) enters
## edge a-b. Returns {"p", "by"} (the most dangerous lord).
func edge_risk(owner: String, seller_owner: String, a: String, b: String, escort: int = 0) -> Dictionary:
	var amb: Dictionary = cfg().get("ambush", {})
	var base: float = float(amb.get("base_chance", 0.03)) * float(route_cfg(_route_type(a, b)).get("risk", 1.0))
	var pers: Dictionary = amb.get("personality_mult", {})
	var best: float = 0.0
	var by: String = ""
	var seen: Dictionary = {}
	for n: String in [a, b]:
		var o: String = node_owner(n)
		if o != "" and not seen.has(o):
			seen[o] = 1.0
	# Lords holding a neighbouring node watch the road too.
	for n: String in [a, b]:
		for nb: String in Game.roads.adjacency.get(n, []):
			var o: String = node_owner(nb)
			if o != "" and not seen.has(o):
				seen[o] = float(amb.get("scouted_mult", 0.5))
	for o: String in seen:
		if friendly(owner, o):
			continue
		var p: float = base * float(seen[o]) * float(pers.get(_personality(o), 1.0))
		if o == seller_owner:
			p *= float(amb.get("seller_mult", 0.5))
		if p > best:
			best = p
			by = o
	var bandit: float = _bandit_mult(a, b)
	if bandit > 0.0 and base * bandit > best:
		best = base * bandit
		by = "bandits"
	# Issue #209: Open Roads exposes the owner's caravans.
	best *= 1.0 + Game.town_life.edict_value(owner, "ambush")
	if escort > 0:
		best *= maxf(float(amb.get("escort_deterrence_min", 0.3)),
			1.0 - float(amb.get("escort_deterrence_per_unit", 0.12)) * float(escort))
	return {"p": best, "by": by}


static func _personality(o: String) -> String:
	return o if o in ["baron", "warlord", "merchant", "bandits"] else "player"


## Bandit warbands (the world event) make the roads near their town unsafe.
func _bandit_mult(a: String, b: String) -> float:
	var hops: int = int(sub("ambush", "bandit_event_hops", 2))
	for e: Dictionary in Game.world_events.active:
		if String(e.get("kind", "")) != "bandits":
			continue
		var town_id: String = String(e.get("town", ""))
		if town_id == "" or not Game.roads.nodes.has(town_id):
			continue
		var near: Dictionary = Game.roads.nodes_within([town_id] as Array[String], hops)
		if near.has(a) or near.has(b):
			return sub("ambush", "bandit_event_mult", 2.5)
	return 0.0


## Route from seller to buyer for `owner`'s caravan, avoiding other towns and
## the land of lords who embargo `owner`. [] when no route exists.
func route(seller: String, buyer: String, owner: String, seller_owner: String, pref: String = "") -> Array[String]:
	var out: Array[String] = []
	var roads: RoadGraph = Game.roads
	if roads == null or not roads.nodes.has(seller) or not roads.nodes.has(buyer):
		return out
	if pref == "":
		pref = pref_of(owner)
	var banned: Array[String] = embargoes_on(owner)
	var safe_w: float = num("safe_weight", 3.0) if pref == SAFE else 0.0
	var dist: Dictionary = {seller: 0.0}
	var prev: Dictionary = {}
	var open: Array[String] = [seller]
	var closed: Dictionary = {}
	while not open.is_empty():
		var bi: int = 0
		for i: int in open.size():
			if float(dist[open[i]]) < float(dist[open[bi]]):
				bi = i
		var cur: String = open[bi]
		open.remove_at(bi)
		if cur == buyer:
			break
		closed[cur] = true
		for nb: String in roads.adjacency.get(cur, []):
			if closed.has(nb):
				continue
			if nb != buyer and String(roads.nodes[nb]["kind"]) == "town":
				continue
			if nb != buyer and not banned.is_empty() and banned.has(node_owner(nb)):
				continue
			var cost: float = _edge_time(cur, nb)
			if safe_w > 0.0:
				cost *= 1.0 + safe_w * float(edge_risk(owner, seller_owner, cur, nb)["p"]) * 10.0
			var d: float = float(dist[cur]) + cost
			if not dist.has(nb) or d < float(dist[nb]):
				dist[nb] = d
				prev[nb] = cur
				if not open.has(nb):
					open.append(nb)
	if not dist.has(buyer):
		return out
	var node: String = buyer
	out.append(node)
	while node != seller:
		node = prev[node]
		out.push_front(node)
	return out


## Why a fill from `seller_id` to `buyer_id` cannot be shipped, or "".
func ship_block_reason(seller_id: String, buyer_id: String) -> String:
	if not enabled():
		return ""
	var s: Town = Game.town(seller_id)
	var b: Town = Game.town(buyer_id)
	if s == null or b == null:
		return "No such town"
	if Game.invested(seller_id) or Game.invested(buyer_id):
		return "%s is under siege" % (s.display_name if Game.invested(seller_id) else b.display_name)
	if embargoed(s.owner, b.owner):
		return "Embargo between %s and %s" % [Game.owner_name(s.owner), Game.owner_name(b.owner)]
	if route(seller_id, buyer_id, b.owner, s.owner).is_empty():
		return "No open road (embargo)"
	return ""


# --- shipping ------------------------------------------------------------------

## Units of `resource` on the road to `town_id`.
func incoming(town_id: String, resource: String = "") -> int:
	var n: int = 0
	for c: Dictionary in caravans:
		if String(c["buyer"]) == town_id and (resource == "" or String(c["resource"]) == resource):
			n += int(c["units"])
	return n


## Loads `units` of `resource` (paid `gold`) on caravans from seller to buyer.
## Returns the caravans made (empty when shipping is off: the goods land now).
func ship(seller_id: String, buyer_id: String, resource: String, units: int, gold: int) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	var buyer: Town = Game.town(buyer_id)
	var seller: Town = Game.town(seller_id)
	if buyer == null or seller == null or units <= 0:
		return made
	var path: Array[String] = route(seller_id, buyer_id, buyer.owner, seller.owner) if enabled() else ([] as Array[String])
	if path.size() < 2:
		buyer.stock[resource] = float(buyer.stock.get(resource, 0.0)) + float(units)
		return made
	# Small top-ups join a caravan that has only just left.
	var window: float = num("merge_window_s", 6.0)
	for c: Dictionary in caravans:
		if String(c["seller"]) == seller_id and String(c["buyer"]) == buyer_id and String(c["resource"]) == resource \
				and Game.clock - float(c["started"]) <= window and int(c["edge"]) == 0:
			c["units"] = int(c["units"]) + units
			c["gold"] = int(c["gold"]) + gold
			bump("units_sent", units)
			return made
	var per: int = maxi(1, int(num("units_per_caravan", 40.0)))
	var count: int = clampi(ceili(float(units) / float(per)), 1, maxi(1, int(num("max_caravans_per_fill", 3.0))))
	var left_units: int = units
	var left_gold: int = gold
	for i: int in count:
		var u: int = left_units if i == count - 1 else int(units / count)
		var g: int = left_gold if i == count - 1 else int(gold / count)
		left_units -= u
		left_gold -= g
		var c: Dictionary = {
			"id": _next_id, "owner": buyer.owner, "buyer": buyer_id, "seller": seller_id,
			"seller_owner": seller.owner, "resource": resource, "units": u, "gold": g,
			"path": path.duplicate(), "edge": 0, "into": -float(i) * 2.0, "escort": {}, "escort_town": "",
			"pref": pref_of(buyer.owner), "started": Game.clock, "tolled": {},
		}
		_next_id += 1
		_assign_escort(c, buyer)
		caravans.append(c)
		made.append(c)
		bump("sent")
		bump("units_sent", u)
		_enter_edge(c)
		Game.caravan_spawned.emit(c)
	return made


func _escort_size(c: Dictionary) -> int:
	var n: int = 0
	for u: String in (c["escort"] as Dictionary):
		n += int(c["escort"][u])
	return n


## Escorts in transit for `owner` (all its caravans).
func escorts_out(owner: String) -> int:
	var n: int = 0
	for c: Dictionary in caravans:
		if String(c["owner"]) == owner:
			n += _escort_size(c)
	return n


func _assign_escort(c: Dictionary, buyer: Town) -> void:
	var want: int = escort_of(buyer.owner)
	if want <= 0 or int(c["gold"]) < int(sub("escort", "min_cargo_gold", 6)):
		return
	want = mini(want, int(sub("escort", "max_units", 6)) - escorts_out(buyer.owner))
	if want <= 0:
		return
	var pool: Dictionary = Game._formable_units(buyer)
	var ids: Array = pool.keys()
	ids.sort()
	var picked: Dictionary = {}
	var got: int = 0
	for u: String in ids:
		if got >= want:
			break
		if u in ["catapult", "ram", "trebuchet"]:
			continue
		var take: int = mini(want - got, int(pool[u]))
		if take > 0:
			picked[u] = take
			got += take
	if picked.is_empty():
		return
	Game._pull_home_units(buyer, picked)
	for u: String in picked:
		var take: int = mini(int(picked[u]), int(buyer.units.get(u, 0)))
		if take <= 0:
			picked.erase(u)
			continue
		picked[u] = take
		Town.add_units(buyer.units, {u: take}, -1)
		Town.add_units(buyer.away, {u: take})
	buyer.units = Game._clean_units(buyer.units)
	c["escort"] = picked
	c["escort_town"] = buyer.id


func _return_escort(c: Dictionary, lost: Dictionary = {}) -> void:
	var t: Town = Game.town(String(c.get("escort_town", "")))
	var esc: Dictionary = c["escort"]
	if t == null or esc.is_empty():
		return
	for u: String in esc:
		var n: int = int(esc[u])
		Town.add_units(t.away, {u: n}, -1)
		var back: int = n - int(lost.get(u, 0))
		if back > 0 and t.owner == String(c["owner"]):
			Town.add_units(t.units, {u: back})
	t.away = Game._clean_units(t.away)
	c["escort"] = {}


## Units lost from the escort (the first units in id order).
func _escort_losses(c: Dictionary, count: int) -> Dictionary:
	var lost: Dictionary = {}
	var ids: Array = (c["escort"] as Dictionary).keys()
	ids.sort()
	for u: String in ids:
		if count <= 0:
			break
		var n: int = mini(count, int(c["escort"][u]))
		lost[u] = n
		count -= n
	return lost


# --- stepping ------------------------------------------------------------------

func step(dt: float) -> void:
	if caravans.is_empty():
		_expire_embargoes()
		return
	var arrived: Array[Dictionary] = []
	for c: Dictionary in caravans:
		if _advance(c, dt):
			arrived.append(c)
	for c: Dictionary in arrived:
		_deliver(c)
	_check_left -= dt
	if _check_left <= 0.0:
		_check_left = num("check_every_s", 0.5)
		_army_ambushes()
	_expire_embargoes()


func _expire_embargoes() -> void:
	for e: Dictionary in embargoes.duplicate():
		if Game.clock >= float(e["until"]):
			embargoes.erase(e)
			Game.embargo_changed.emit(String(e["by"]), String(e["against"]), false)


## Moves a caravan along its path; true when it reached the buyer.
func _advance(c: Dictionary, dt: float) -> bool:
	var path: Array = c["path"]
	var left: float = dt
	var speed_base: float = num("caravan_speed", 2.4) * _caravan_speed_mult(c)
	while left > 0.0:
		var i: int = int(c["edge"])
		if i >= path.size() - 1:
			return true
		var a: String = path[i]
		var b: String = path[i + 1]
		var seg: float = Game.roads.edge_length(a, b)
		var speed: float = speed_base * float(route_cfg(_route_type(a, b)).get("speed", 1.0))
		var into: float = float(c["into"])
		var need: float = (seg - into) / speed
		if need > left:
			c["into"] = into + left * speed
			return false
		left -= maxf(need, 0.0)
		c["edge"] = i + 1
		c["into"] = 0.0
		if i + 1 >= path.size() - 1:
			return true
		if not _enter_edge(c):
			return false
	return false


func position(c: Dictionary) -> Vector3:
	var path: Array = c["path"]
	var i: int = int(c["edge"])
	if path.is_empty():
		return Vector3.ZERO
	if i >= path.size() - 1:
		return Game.roads.position_of(String(path[path.size() - 1]))
	var a: Vector3 = Game.roads.position_of(String(path[i]))
	var b: Vector3 = Game.roads.position_of(String(path[i + 1]))
	var seg: float = a.distance_to(b)
	return a.lerp(b, clampf(float(c["into"]) / maxf(seg, 0.001), 0.0, 1.0))


func eta(c: Dictionary) -> float:
	var path: Array = c["path"]
	var i: int = int(c["edge"])
	var total: float = 0.0
	for k: int in range(i, path.size() - 1):
		total += _edge_time(String(path[k]), String(path[k + 1]))
	if i < path.size() - 1:
		total -= maxf(0.0, float(c["into"])) / (num("caravan_speed", 2.4)
			* float(route_cfg(_route_type(String(path[i]), String(path[i + 1]))).get("speed", 1.0)))
	return maxf(0.0, total / _caravan_speed_mult(c))


func caravan(id: int) -> Dictionary:
	for c: Dictionary in caravans:
		if int(c["id"]) == id:
			return c
	return {}


## Rolls the land ambush and pays pact tolls as a caravan starts an edge.
## Returns false when the caravan was lost.
func _enter_edge(c: Dictionary) -> bool:
	var path: Array = c["path"]
	var i: int = int(c["edge"])
	if i >= path.size() - 1:
		return true
	var a: String = path[i]
	var b: String = path[i + 1]
	_pay_tolls(c, a, b)
	var risk: Dictionary = edge_risk(String(c["owner"]), String(c["seller_owner"]), a, b, _escort_size(c))
	var p: float = float(risk["p"])
	if p > 0.0 and not ambush_off_for_tests and rng.randf() < p:
		var by: String = String(risk["by"])
		var power: float = sub("ambush", "raider_power_base", 3.0) + sub("ambush", "raider_power_per_min", 0.08) * Game.clock / 60.0
		return not _ambush(c, by, power, "bandit" if by == "bandits" else "land", null)
	return true


func _pay_tolls(c: Dictionary, a: String, b: String) -> void:
	var share: float = sub("pact", "toll_share", 0.05)
	if share <= 0.0:
		return
	var owner: String = String(c["owner"])
	for n: String in [a, b]:
		var o: String = node_owner(n)
		if o == "" or o == owner or o == String(c["seller_owner"]) or (c["tolled"] as Dictionary).has(o) or not pact(owner, o):
			continue
		c["tolled"][o] = true
		var fee: int = maxi(1, ceili(float(c["gold"]) * share))
		var payer: Town = Game.town(String(c["buyer"]))
		var payee: Town = Game._first_town_of(o)
		if payer == null or payee == null or not Treasury.pay(payer, fee):
			continue
		Treasury.add(payee, fee)
		bump("tolls")
		bump("toll_gold", fee)


## Raiding armies and bandit warbands waylay caravans they come close to.
func _army_ambushes() -> void:
	if ambush_off_for_tests:
		return
	var radius: float = sub("ambush", "army_radius", 7.0)
	for a: Army in Game.armies:
		if a.size() <= 0 or a.engagement_id >= 0 or a.mode == Army.Mode.RETURN:
			continue
		if a.owner != "bandits" and not (a.mode in [Army.Mode.RAID, Army.Mode.CAPTURE, Army.Mode.INTERCEPT]):
			continue
		if Game.clock < float(army_cooldown.get(a.id, -1.0)):
			continue
		var loc: String = a.location()
		if loc != "" and Game.roads.nodes.has(loc) and String(Game.roads.nodes[loc]["kind"]) in ["town", "fort"]:
			continue
		var at: Vector3 = a.position(Game.roads)
		for c: Dictionary in caravans.duplicate():
			if friendly(String(c["owner"]), a.owner):
				continue
			if position(c).distance_to(at) > radius:
				continue
			army_cooldown[a.id] = Game.clock + sub("ambush", "army_cooldown_s", 40.0)
			_ambush(c, a.owner, float(a.size()), "army", a)
			break


## Fights an ambush. Returns true when the caravan was taken.
func _ambush(c: Dictionary, by: String, power: float, kind: String, army: Army) -> bool:
	var place: String = _place(c)
	var escort: int = _escort_size(c)
	var e_power: float = float(escort) * sub("ambush", "escort_power_per_unit", 1.5)
	var route_type: String = _route_type(String(c["path"][int(c["edge"])]),
		String(c["path"][mini(int(c["edge"]) + 1, (c["path"] as Array).size() - 1)]))
	if escort > 0 and rng.randf() < e_power / (e_power + maxf(power, 0.1)):
		var lost: int = 1 if rng.randf() < 0.5 else 0
		if lost > 0:
			var gone: Dictionary = _escort_losses(c, lost)
			for u: String in gone:
				Town.add_units(c["escort"], {u: int(gone[u])}, -1)
				var t: Town = Game.town(String(c["escort_town"]))
				if t != null:
					Town.add_units(t.away, {u: int(gone[u])}, -1)
			c["escort"] = Game._clean_units(c["escort"])
			bump("escort_lost", lost)
		bump("repelled")
		Game._on_caravan_ambush(c, by, place, false)
		return false
	# Taken: the escort loses half and the cargo goes to the raider.
	if escort > 0:
		var lost_n: int = ceili(float(escort) / 2.0)
		var lost: Dictionary = _escort_losses(c, lost_n)
		bump("escort_lost", lost_n)
		_return_escort(c, lost)
	var res: String = String(c["resource"])
	var units: int = int(c["units"])
	if army != null and by != "bandits":
		var home: Town = Game.town(army.origin)
		if home == null or home.owner != by:
			home = Game._first_town_of(by)
		if home != null:
			var cap: float = Economy.cap(home, res)
			home.stock[res] = minf(cap, float(home.stock.get(res, 0.0)) + float(units))
	elif by != "bandits" and by != "":
		var home2: Town = Game._first_town_of(by)
		if home2 != null:
			var cap2: float = Economy.cap(home2, res)
			home2.stock[res] = minf(cap2, float(home2.stock.get(res, 0.0)) + float(units))
	bump("ambushed")
	bump(kind + "_ambushes")
	if String(c["owner"]) == Game.PLAYER_TOWN:
		bump("player_lost")
	bump("gold_lost", float(c["gold"]))
	bump("units_lost", units)
	var by_route: Dictionary = stats.get("by_route", {})
	by_route[route_type] = int(by_route.get(route_type, 0)) + 1
	stats["by_route"] = by_route
	var by_lord: Dictionary = stats.get("by_raider", {})
	by_lord[by] = int(by_lord.get(by, 0)) + 1
	stats["by_raider"] = by_lord
	caravans.erase(c)
	Game._on_caravan_ambush(c, by, place, true)
	return true


func _place(c: Dictionary) -> String:
	var path: Array = c["path"]
	var i: int = mini(int(c["edge"]) + 1, path.size() - 1)
	for n: String in [String(path[i]), String(path[int(c["edge"])])]:
		var nm: String = String(Game.roads.nodes[n].get("name", ""))
		if nm != "":
			return nm
	return "the road"


func _deliver(c: Dictionary) -> void:
	caravans.erase(c)
	var t: Town = Game.town(String(c["buyer"]))
	var res: String = String(c["resource"])
	if t != null:
		var cap: float = Economy.cap(t, res)
		t.stock[res] = minf(cap, float(t.stock.get(res, 0.0)) + float(c["units"])) if not is_inf(cap) \
			else float(t.stock.get(res, 0.0)) + float(c["units"])
		Game.resources_changed.emit(t.id)
	_return_escort(c)
	bump("delivered")
	bump("units_delivered", float(c["units"]))
	Game.caravan_arrived.emit(c)


## Lands every caravan now (tests, shutting shipping off).
func deliver_all() -> void:
	for c: Dictionary in caravans.duplicate():
		_deliver(c)


# --- AI ------------------------------------------------------------------------

## AI lords propose trade pacts by personality (the Merchant loves them) to
## the lord they like best; the receiver judges it like any treaty.
func _ai_pact(me: String, lords: Array[String]) -> void:
	if Game.clock < float(next_pact_check.get(me, sub("pact", "first_s", 240.0))):
		return
	next_pact_check[me] = Game.clock + sub("pact", "ai_check_every_s", 150.0)
	var chance: float = float((cfg().get("pact", {}) as Dictionary).get("personality_chance", {}).get(_personality(me), 0.0))
	if chance <= 0.0 or rng.randf() >= chance:
		return
	var best: String = ""
	var best_rel: int = int(sub("pact", "min_relation", -20))
	for o: String in lords:
		if o == me or Game._first_town_of(o) == null:
			continue
		if o == Game.PLAYER_TOWN and Game.clock < Game.treaties.next_player_proposal and not Game._player_is_ai():
			continue
		if Game.treaty_block_reason(me, o, "trade_pact") != "":
			continue
		var rel: int = Game.diplomacy.relation(me, o)
		if rel > best_rel:
			best_rel = rel
			best = o
	if best == "":
		return
	if best == Game.PLAYER_TOWN and not Game._player_is_ai():
		Game.treaties.next_player_proposal = Game.clock + Treaties.num("player_proposal_gap_s", 150.0)
	Game.propose_treaty(me, best, "trade_pact")


## AI lords declare embargoes by personality: the Warlord on the lord it hates
## most, the Baron on the crown leader, the Merchant almost never.
func ai_step(lords: Array[String], is_ai: Callable) -> void:
	var every: float = sub("embargo", "ai_check_every_s", 90.0)
	for me: String in lords:
		if not bool(is_ai.call(me)) or Game._first_town_of(me) == null:
			continue
		_ai_pact(me, lords)
		if Game.clock < float(next_embargo_check.get(me, sub("embargo", "first_s", 300.0))):
			continue
		next_embargo_check[me] = Game.clock + every
		var mine: int = 0
		for e: Dictionary in embargoes:
			if String(e["by"]) == me:
				mine += 1
		if mine >= int(sub("embargo", "max_per_lord", 1)):
			continue
		var chance: float = float((cfg().get("embargo", {}) as Dictionary).get("personality_chance", {}).get(_personality(me), 0.1))
		if rng.randf() >= chance:
			continue
		var target: String = ""
		var best: float = sub("embargo", "min_grudge", 1.5)
		for o: String in lords:
			if o == me or Game._first_town_of(o) == null or block_reason(me, o) != "":
				continue
			var g: float = Game.rivalry.grudge(me, o)
			if _personality(me) == "baron" and o == Game.crown_leader():
				g += 2.0
			if g > best:
				best = g
				target = o
		if target != "":
			Game.declare_embargo(me, target)
