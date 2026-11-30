class_name InfoText
extends RefCounted
## Text for the portrait zone (C1 left) and the Info / View Intel tab, per
## selection (see ActionCatalog). Pure functions over Game.


static func units_text(d: Dictionary) -> String:
	return MilitaryTab.units_text(d)


## Population readout for the top bar and the town card (issue #144):
## {"pop", "max", "bonus" (applied), "full_bonus", "share", "grain_in",
## "units_eat", "citizens_eat" (full demand), "net", "status" ("ok" / "short" /
## "starving"), "pop_text", "food_text", "tip"}. "short" means the bonus is
## cut because the granary is empty; "starving" means citizens get no food.
static func population_readout(t: Town) -> Dictionary:
	var max_pop: int = int((Defs.econ("population") as Dictionary).get("max", 0))
	var share: float = Economy.food_share(t)
	var bonus: float = Economy.population_bonus(t)
	var net: Dictionary = Economy.net_rates(t)
	var grain_in: float = float(Economy.production(t)["grain"])
	var units_eat: float = Economy.upkeep(t)
	var citizens_eat: float = Economy.civilian_upkeep(t)
	var status: String = "ok"
	if t.population > 0 and share < 1.0:
		status = "starving" if share <= 0.0 else "short"
	var out: Dictionary = {"pop": t.population, "max": max_pop, "bonus": bonus,
		"full_bonus": Economy.population_bonus_full(t), "share": share, "grain_in": grain_in,
		"units_eat": units_eat, "citizens_eat": citizens_eat, "net": float(net["grain"]), "status": status}
	out["pop_text"] = "Pop %d/%d +%d%% output" % [t.population, max_pop, roundi(bonus * 100.0)]
	out["food_text"] = "Food +%.1f in, -%.1f needed" % [grain_in, units_eat + citizens_eat]
	var tip: String = "Population %d/%d. Each citizen adds +%d%% to wood, stone, iron and grain output and eats %.1f grain/min.\n" % [
		t.population, max_pop, roundi(float((Defs.econ("population") as Dictionary).get("bonus_per_pop", 0.0)) * 100.0),
		float((Defs.econ("population") as Dictionary).get("grain_upkeep_per_min", 0.0))]
	tip += "Production bonus +%d%% (full +%d%%).\n" % [roundi(bonus * 100.0), roundi(float(out["full_bonus"]) * 100.0)]
	tip += "Grain per minute: +%.1f produced, -%.1f units, -%.1f citizens, net %+.1f." % [grain_in, units_eat, citizens_eat, float(net["grain"])]
	if status != "ok":
		tip += "\nGranary empty: citizens get %d%% of their food, so the bonus is cut and one citizen starves every %ds." % [
			roundi(share * 100.0), int((Defs.econ("population") as Dictionary).get("starve_interval_s", 0.0))]
	out["tip"] = tip
	return out


## {"title", "subtitle", "lines": Array[String], "owner", "color", "bar", "bar_text"}
## "bar" < 0 hides the progress / strength bar.
static func portrait(sel: Dictionary) -> Dictionary:
	var kind: String = sel.get("kind", "none")
	var out: Dictionary = {"title": "", "subtitle": "", "lines": [] as Array[String], "owner": "neutral",
		"color": Palette.NEUTRAL, "bar": -1.0, "bar_text": ""}
	var lines: Array[String] = []
	match kind:
		"none", "own_town":
			var t: Town = Game.player_town() if kind == "none" else Game.site(sel.get("site", Game.player_town_id()))
			if t == null:
				t = Game.player_town()
			if t == null:
				return out
			out["title"] = t.display_name
			var managed: String = "Your capital" if t.id == Game.PLAYER_TOWN else "Your managed town"
			var status: String = managed if kind == "none" else "Town Hall L%d" % t.level("town_hall")
			out["subtitle"] = "%s · Mood %d" % [status, roundi(Game.town_mood(t.id))]
			out["owner"] = t.owner
			out["color"] = Palette.lord(t.owner, t.color)
			lines.append("Wall L%d · Garrison %d · Plots %d/%d" % [t.level("wall"), t.unit_count(), t.plots_used(), t.plot_cap()])
			lines.append("Armies %d/%d · Build queue %d/%d" % [Game.armies_of_town(t.id).size(), Game.army_cap(t.id), t.queue.size(), t.queue_slots()])
			var pr: Dictionary = population_readout(t)
			lines.append("%s · %s" % [pr["pop_text"], pr["food_text"]])
			if not t.queue.is_empty():
				var q: Dictionary = t.queue[0]
				out["bar"] = 1.0 - float(q["time_left"]) / maxf(float(q["time_total"]), 0.001)
				out["bar_text"] = "%s → L%d" % [t.queue_label(q), int(q["to_level"])]
		"building", "plot":
			var t: Town = Game.town(sel["site"])
			var target: String = sel["target"]
			var d: Dictionary = t.def_of(target)
			out["title"] = String(d.get("name", "Empty plot"))
			out["owner"] = t.owner
			out["color"] = Palette.lord(t.owner, t.color)
			var lv: int = t.target_level(target)
			var where: String = ""
			if Town.is_plot_target(target):
				where = " · inside" if bool(t.plots[Town.plot_index(target)]["inside"]) else " · outside (+25%, raidable)"
			out["subtitle"] = ("Empty plot%s · Plots %d/%d" % [where, t.plots_used(), t.plot_cap()]) if kind == "plot" else "Level %d/%d%s" % [lv, int(d["max_level"]), where]
			lines.append("Press Build (%s) to choose a building" % ActionCatalog.key_label("build") if kind == "plot" else BuildTab.effect_text(t, target))
			for q: Dictionary in t.queue:
				if q["target"] == target:
					out["bar"] = 1.0 - float(q["time_left"]) / maxf(float(q["time_total"]), 0.001)
					out["bar_text"] = "Building L%d · %s left" % [int(q["to_level"]), Game.format_clock(ceilf(float(q["time_left"])))]
					break
		"enemy_town", "fort", "exchange":
			var t: Town = Game.site(sel["site"])
			if t == null:
				out["title"] = String(Game.roads.nodes[sel["site"]]["name"])
				out["subtitle"] = "Neutral market · trade for gold"
				out["color"] = Color(0.9, 0.8, 0.4)
				lines.append("Buy and sell resources at the market price in gold, 5% spread")
			else:
				out["title"] = t.display_name
				out["owner"] = t.owner
				out["color"] = Palette.lord(t.owner, t.color) if not t.is_fort or t.owner == Game.PLAYER_TOWN else Palette.NEUTRAL
				out["subtitle"] = "%s of %s" % ["Fort" if t.is_fort else "Town", Game.owner_name(t.owner)]
				lines.append("Wall L%d%s" % [t.level("wall"), " · BREACHED" if t.breach != "" else ""])
				if t.owner == Game.PLAYER_TOWN:
					lines.append("Garrison: " + units_text(t.units))
				if t.owner != "neutral" and t.owner != Game.PLAYER_TOWN:
					var rel: int = Game.diplomacy.relation(Game.PLAYER_TOWN, t.owner)
					lines.append("Relation %+d%s" % [rel, " · Allied" if Game.diplomacy.allied(Game.PLAYER_TOWN, t.owner) else ""])
					lines.append("Raid reward %d%%" % Game.raid_reward_pct(t.owner))
		"own_army", "enemy_army":
			var a: Army = Game.army(int(sel["army"]))
			if not Game.army_visible(a, Game.PLAYER_TOWN):
				return out
			out["title"] = a.name if a.name != "" else "%s army" % Game.owner_name(a.owner)
			out["owner"] = a.owner
			var home: Town = Game.town(a.origin)
			out["color"] = Palette.lord(a.owner, home.color if home != null else Palette.NEUTRAL)
			if kind == "enemy_army":
				out["title"] = "Army"
				out["subtitle"] = "Army of %s" % Game.owner_name(a.owner)
				var intel: Dictionary = Game.intel_report(a.id, Game.PLAYER_TOWN)
				if intel.has("attacker"):
					lines.append(Intel.describe(intel, "", false))
				lines.append_array(commander_lines(a))
				out["lines"] = lines
				return out
			var tail: String = Army.STATE_NAMES[a.state]
			if a.engagement_id >= 0:
				tail = "In battle"
			elif a.state == Army.State.MARCHING:
				tail = "Marching · ETA %s" % Game.format_clock(ceilf(Game.army_eta(a)))
			elif a.state == Army.State.RAIDING:
				tail = "Raiding %d%%" % roundi(Game.raid_progress(a) * 100.0)
			var dest: Town = Game.site(a.order_target)
			var where: String = dest.display_name if dest != null else String(Game.roads.nodes.get(a.order_target, {}).get("name", ""))
			out["subtitle"] = "%s%s · %s" % [a.order_name(), " → " + where if where != "" else "", tail]
			lines.append(units_text(a.units))
			lines.append_array(commander_lines(a))
			var flags: PackedStringArray = []
			if a.fight_to_last:
				flags.append("Fight to the last")
			if not a.loot.is_empty():
				flags.append("Carrying " + MilitaryTab.cost_short(a.loot))
			if not flags.is_empty():
				lines.append(" · ".join(flags))
			out["bar"] = a.strength()
			out["bar_text"] = "Strength %d%%" % roundi(a.strength() * 100.0)
	out["lines"] = lines
	return out


## Combat v3 (issue #161): commander and veterancy lines for the army panel.
## "[SA] Sir Aldric · L2 · Iron Will, Hawkeye" and "Veterancy: Seasoned ^".
static func commander_lines(a: Army) -> Array[String]:
	var out: Array[String] = []
	var c: Commander = a.commander
	if c != null:
		var st: String = "" if c.is_ready() else " · wounded %s" % Game.format_clock(ceilf(c.wounded_left))
		out.append("[%s] %s · L%d · %s%s" % [c.initials(), c.hero_name(), c.level, c.traits_text(), st])
	elif a.owner == Game.PLAYER_TOWN and a.name != "":
		out.append("No commander (hire one at the Military)")
	out.append("Veterancy: %s %s" % [a.veterancy_name(), Commander.chevrons(a.veterancy)])
	return out


## L4 (Spy Network) inspect of an enemy town or fort for the Info / View Intel
## tab, or a hint line when the player's intel is too low.
static func inspect_lines(site_id: String) -> Array[String]:
	var lines: Array[String] = []
	var d: Dictionary = Game.inspect_town(site_id)
	if d.is_empty():
		if Game.site(site_id) != null and Game.site(site_id).owner != Game.PLAYER_TOWN:
			lines.append("Research Spy Network at a Watchtower L3 to inspect this town")
		return lines
	lines.append("")
	lines.append("[b]Spy Network report[/b]")
	lines.append_array(Intel.inspect_lines(d))
	return lines


## Info / View Intel tab body (BBCode).
static func describe(sel: Dictionary) -> String:
	var p: Dictionary = portrait(sel)
	var lines: PackedStringArray = ["[b]%s[/b]" % p["title"], String(p["subtitle"])]
	for l: String in p["lines"]:
		lines.append(l)
	if sel.get("kind", "") == "own_town":
		lines.append(EdictsPanel.mood_line(String(sel.get("site", Game.player_town_id()))))
	if sel.get("kind", "") in ["enemy_town", "fort"]:
		lines.append_array(inspect_lines(String(sel.get("site", ""))))
	if sel.get("kind", "") == "building" or sel.get("kind", "") == "plot":
		var t: Town = Game.town(sel["site"])
		lines.append("")
		lines.append(String(t.def_of(sel["target"]).get("description", "")))
		lines.append(ActionCatalog.tooltip_text(sel, "upgrade"))
	return "\n".join(lines)
