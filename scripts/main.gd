extends Node3D
## Main scene glue: map clicks select things for the command panel, hotkeys,
## and the world layers. All UI lives in MatchUI (scripts/ui/match_ui.gd).

@onready var camera_rig: CameraRig = $CameraRig
@onready var world: Node3D = $World
@onready var armies: Node3D = $Armies

const WarningBanner := preload("res://scripts/ui/warning_banner.gd")
const EndScreen := preload("res://scripts/ui/end_screen.gd")
const Tutorial := preload("res://scripts/ui/tutorial.gd")
const MatchUI := preload("res://scripts/ui/match_ui.gd")
const TownVisual := preload("res://scripts/world/town_visual.gd")
const RoutePreview := preload("res://scripts/world/route_preview.gd")
const EngagementLayer := preload("res://scripts/world/engagement_layer.gd")
const StressTest := preload("res://scripts/world/stress_test.gd")
const BuildHighlights := preload("res://scripts/world/build_highlights.gd")
const CombatCallouts := preload("res://scripts/world/combat_callouts.gd")

## Phase C top bar, command panel, pop-ups.
var ui: Control
var route_preview: Node3D
## Build-mode plot markers (issue #139).
var highlights: Node3D
## Overlays laid out by layout_overlays() (issue #167).
var banner: Control
var combat_alert: Control
var tut: Control
var tips_card: Control
var context_hints: ContextHints
var arc_hud: Control
var title_ceremony: TitleCeremony
var campaign_result: ScreenPanel
var campaign_cinematic: CampaignCinematic
var photo_mode: PhotoMode
var lord_feed: LordFeed
var _left_rail: ScrollContainer
var _left_cards: VBoxContainer
## Issue #177: day / night + winter look, ambient soundscape, map overlay.
var atmosphere: Atmosphere
var wonders: WonderLayer
var crises: CrisisLayer
var soundscape: Soundscape
var map_overlay: MapOverlay
var hover_card: HoverCard
## Issue #170: real seconds of unpaused play since the last autosave.
var autosave_timer: float = 0.0
var _js_visibility: Variant = null
var _touch := TouchMap.new()


func _ready() -> void:
	TouchMap.configure_view(get_tree().root)
	Game.ai_enabled = true
	# Issue #164: crowns, world events and AI rivalry run in real matches.
	Game.arc_enabled = true
	var battles := EngagementLayer.new()
	battles.name = "EngagementLayer"
	add_child(battles)
	# Combat v2 floating hit callouts (issue #153).
	add_child(CombatCallouts.new())
	atmosphere = Atmosphere.new()
	atmosphere.world = world
	atmosphere.camera_rig = camera_rig
	add_child(atmosphere)
	soundscape = Soundscape.new()
	soundscape.camera_rig = camera_rig
	add_child(soundscape)
	# Issue #195: wonders rise next to their towns.
	wonders = WonderLayer.new()
	add_child(wonders)
	wonders.completed.connect(_on_wonder_completed)
	crises = CrisisLayer.new()
	crises.world = world
	add_child(crises)
	# Issue #202: caravans on the trade roads.
	add_child(CaravanLayer.new())
	add_child(SiegeCampLayer.new())
	map_overlay = MapOverlay.new()
	map_overlay.camera_rig = camera_rig
	add_child(map_overlay)
	route_preview = RoutePreview.new()
	route_preview.name = "RoutePreview"
	add_child(route_preview)
	_left_rail = _overlay_rail("WestHud")
	_left_cards = _left_rail.get_child(0)
	ui = MatchUI.new()
	ui.toast_parent = _left_cards
	ui.camera_rig = camera_rig
	ui.route_preview = route_preview
	$UI.add_child(ui)
	ui.minimap.set("camera_rig", camera_rig)
	ui.menu_popup.photo_requested.connect(_open_photo)
	ui.army_selected.connect(func(id: int) -> void: armies.selected_id = id)
	ui.select_army_requested.connect(func() -> void: select_army())
	highlights = BuildHighlights.new()
	add_child(highlights)
	ui.build_mode_changed.connect(_on_build_mode_changed)
	Game.player_town_changed.connect(func(_id: String) -> void:
		if ui.build_mode:
			_on_build_mode_changed(true))
	Game.build_started.connect(_on_build_started)
	banner = WarningBanner.new()
	banner.theme = UiTheme.get_theme()
	$UI.add_child(banner)
	combat_alert = preload("res://scripts/ui/combat_alert.gd").new()
	$UI.add_child(combat_alert)
	combat_alert.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
	if Game.campaign.active():
		_left_cards.add_child(CampaignGoals.new())
		campaign_result = preload("res://scripts/ui/campaign_result.gd").new()
		$UI.add_child(campaign_result)
		campaign_cinematic = CampaignCinematic.new()
		campaign_cinematic.rig = camera_rig
		campaign_cinematic.hud = $UI
		add_child(campaign_cinematic)
		campaign_cinematic.finished.connect(_on_campaign_cinematic_finished)
	else:
		tut = Tutorial.new()
		_left_cards.add_child(tut)
		tut.set_anchors_preset(Control.PRESET_TOP_LEFT)
		tips_card = preload("res://scripts/ui/advisor_tip_card.gd").new()
		_left_cards.add_child(tips_card)
		var end := EndScreen.new()
		end.anchor_left = 0.5
		end.anchor_right = 0.5
		end.anchor_top = 0.5
		end.anchor_bottom = 0.5
		end.offset_left = -290.0
		end.offset_right = 290.0
		end.offset_top = -250.0
		end.offset_bottom = 250.0
		end.grow_horizontal = Control.GROW_DIRECTION_BOTH
		end.grow_vertical = Control.GROW_DIRECTION_BOTH
		end.theme = UiTheme.get_theme()
		$UI.add_child(end)
	Game.match_ended.connect(_on_match_ended)
	if Game.is_spectating():
		# Issue #217: replay = spectator mode. The HUD shows but takes no orders.
		ui.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		$UI.add_child(ReplayBar.new())
	# Issue #195: Wonders & Titles panel.
	var realm := RealmPanel.new()
	realm.theme = UiTheme.get_theme()
	$UI.add_child(realm)
	# Issue #209: Edicts & Mood panel.
	var edicts := EdictsPanel.new()
	edicts.theme = UiTheme.get_theme()
	$UI.add_child(edicts)
	title_ceremony = TitleCeremony.new()
	$UI.add_child(title_ceremony)
	arc_hud = preload("res://scripts/ui/arc_hud.gd").new()
	arc_hud.set("minimap", ui.minimap)
	arc_hud.theme = UiTheme.get_theme()
	$UI.add_child(arc_hud)
	lord_feed = LordFeed.new()
	_left_cards.add_child(lord_feed)
	context_hints = ContextHints.new()
	context_hints.article_requested.connect(ui.menu_popup.open_encyclopedia)
	_left_cards.add_child(context_hints)
	_left_cards.move_child(context_hints, 0)
	_left_cards.move_child(ui.toasts, -1)
	hover_card = HoverCard.new()
	hover_card.theme = UiTheme.get_theme()
	$UI.add_child(hover_card)
	var map_extent: float = Game.map_extent()
	camera_rig.bounds = maxf(camera_rig.bounds, map_extent)
	camera_rig.max_distance *= map_extent / MapGen.BASE_EXTENT
	focus_player()
	camera_rig.edge_pan = Settings.edge_scroll
	Settings.changed.connect(_on_settings_changed)
	if campaign_result != null:
		if Game.match_over:
			_on_match_ended(Game.match_winner == Game.PLAYER_TOWN, false)
		elif not Game.loaded_from_save:
			_touch.cancel()
			campaign_cinematic.play(Game.campaign.definition(), false)
	if Game.loaded_from_save:
		Game.loaded_from_save = false
		Game.log_event("Match loaded (%s)" % Game.format_clock(Game.clock))
	_hook_tab_hide()
	_touch.tapped.connect(_map_click.bind(MOUSE_BUTTON_LEFT))
	_touch.held.connect(_map_click.bind(MOUSE_BUTTON_RIGHT))
	_touch.moved.connect(camera_rig.touch_move)
	if Game.stress_test or StressTest.should_auto_start():
		Game.stress_test = false
		StressTest.consumed = true
		var st := StressTest.new()
		st.name = "StressTest"
		add_child(st)


func _on_settings_changed() -> void:
	camera_rig.edge_pan = Settings.edge_scroll


func _exit_tree() -> void:
	if Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.disconnect(_on_settings_changed)
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.has_view = false
	if Game.match_ended.is_connected(_on_match_ended):
		Game.match_ended.disconnect(_on_match_ended)


static func _side_color(owner: String, c: Color) -> Color:
	if owner == "player":
		return Color(0.2, 0.4, 0.85)
	if owner == "neutral":
		return Color(0.62, 0.32, 0.18)
	return c


func _on_build_mode_changed(on: bool) -> void:
	var id: String = Game.player_town_id()
	if on and world.sites.has(id):
		highlights.call("show_for", id, world.sites[id])
	else:
		highlights.call("clear")


## A juicy puff of dust where the player's new building goes up.
func _on_build_started(id: String, target: String) -> void:
	var t: Town = Game.town(id)
	if t == null or t.owner != Game.PLAYER_TOWN or not Town.is_plot_target(target) or not world.sites.has(id):
		return
	var site: Node3D = world.sites[id]
	var at: Vector3 = site.to_global(TownVisual.plot_pos(t, Town.plot_index(target)))
	EngagementLayer.spawn_dust(self, at + Vector3(0, 0.4, 0), 14, 1.2)


## Plot index of the managed town under a ground point, or -1.
func managed_plot_at(ground: Vector3) -> int:
	var id: String = Game.player_town_id()
	var t: Town = Game.town(id)
	if t == null or not world.sites.has(id):
		return -1
	var target: String = TownVisual.target_at(t, (world.sites[id] as Node3D).to_local(ground))
	return Town.plot_index(target) if Town.is_plot_target(target) else -1


func _on_match_ended(won: bool, animate: bool = true) -> void:
	Game.paused = true
	if campaign_result == null:
		return
	ui.top_bar.close_popovers()
	ui.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	if campaign_cinematic.active:
		campaign_cinematic.skip()
	if won and animate and campaign_cinematic.play(Game.campaign.definition(), true):
		return
	campaign_result.show_result(won)


func _on_campaign_cinematic_finished(victory: bool) -> void:
	if victory:
		campaign_result.show_result(true)


func _open_photo() -> void:
	if photo_mode == null:
		photo_mode = PhotoMode.new()
		photo_mode.rig = camera_rig
		photo_mode.atmosphere = atmosphere
		photo_mode.hud = $UI
		add_child(photo_mode)
	_touch.cancel()
	photo_mode.open()


func _on_wonder_completed(at: Vector3, owner: String) -> void:
	if owner == Game.PLAYER_TOWN and Settings.wonder_camera and not Settings.reduce_motion \
			and not Game.paused and not Game.match_over and not ui.overlay_open() and not camera_rig.presentation_active:
		camera_rig.glide(at, 63.0, 1.55)


func focus_player() -> void:
	camera_rig.focus(Game.roads.position_of(Game.PLAYER_TOWN))


## Issue #170: autosave every SaveGame.AUTOSAVE_INTERVAL_S of real play.
## Returns the slot written, or "".
func tick_autosave(delta: float) -> String:
	if Game.paused or Game.match_over or Game.stress_test:
		return ""
	autosave_timer += delta
	if autosave_timer < SaveGame.AUTOSAVE_INTERVAL_S:
		return ""
	return autosave_now()


func autosave_now() -> String:
	autosave_timer = 0.0
	if Game.match_over:
		return ""
	var slot: String = SaveGame.autosave(Game)
	if not slot.is_empty() and context_hints != null:
		context_hints.save_progress(slot)
	return slot


## Autosave when the window loses focus or the browser tab is hidden.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_touch.cancel()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_inside_tree() and autosave_timer > 5.0:
			autosave_now()


func _hook_tab_hide() -> void:
	if not OS.has_feature("web"):
		return
	_js_visibility = JavaScriptBridge.create_callback(func(_args: Array) -> void:
		if bool(JavaScriptBridge.eval("document.hidden", true)) and autosave_timer > 5.0:
			autosave_now())
	var doc: JavaScriptObject = JavaScriptBridge.get_interface("document")
	if doc != null:
		doc.addEventListener("visibilitychange", _js_visibility)


func _process(delta: float) -> void:
	tick_autosave(delta)
	# Fights far from here run the FAR sim (5 Hz, no projectile visuals).
	Game.view_point = camera_rig.position
	Game.has_view = true
	layout_overlays()
	if camera_rig.presentation_active or ui.overlay_open() or Game.match_over:
		_touch.cancel()
	else:
		_touch.tick(delta)



## The left rail holds match notifications and guidance.
func _overlay_rail(rail_name: String) -> ScrollContainer:
	var rail := ScrollContainer.new()
	rail.name = rail_name
	rail.theme = UiTheme.get_theme()
	rail.mouse_filter = Control.MOUSE_FILTER_PASS
	rail.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var cards := VBoxContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards.add_theme_constant_override("separation", UiTheme.GAP)
	rail.add_child(cards)
	$UI.add_child(rail)
	return rail


## Keep the sidebars, center notices and live battle within the map band.
func layout_overlays() -> Rect2:
	if banner == null:
		return Rect2()
	var view: Vector2 = ui.get_viewport_rect().size
	var modals: bool = ui.overlay_open() or (campaign_result != null and campaign_result.visible)
	_left_rail.visible = not modals
	arc_hud.visible = not modals
	banner.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if modals else Control.MOUSE_BEHAVIOR_INHERITED
	var gap: float = UiTheme.GAP
	var top: float = ui.top_bar.get_global_rect().end.y + gap
	var sell_popover: Rect2 = ui.top_bar.sell_popover_rect()
	var bottom: float = ui.panel.get_global_rect().position.y - gap
	var left_bottom: float = bottom
	var right_bottom: float = bottom
	if TouchMap.available():
		# The touch command panel is transparent between its three groups.
		# Each column can use the map space above the control in its own lane.
		left_bottom = ui.panel.get_node("Zones/Portrait").get_global_rect().position.y - gap
		right_bottom = ui.minimap.get_global_rect().position.y - gap
		bottom = ui.grid.get_global_rect().position.y - gap
	var width_left: float = clampf(view.x - 620.0, 184.0, 304.0)
	var width_right: float = maxf(UiTheme.STRIP_W, arc_hud.get_combined_minimum_size().x)
	var right_x: float = view.x - width_right - gap
	arc_hud.size = Vector2(width_right, 0.0)
	arc_hud.position = _clear_sell_popover(Rect2(Vector2(right_x, top), arc_hud.size), sell_popover)
	var build_height: float = ui.build_button.get_combined_minimum_size().y
	var build_width: float = maxf(136.0, ui.minimap.size.x)
	ui.build_button.position = Vector2(view.x - build_width - gap, maxf(top, right_bottom - build_height))
	ui.build_button.size = Vector2(build_width, build_height)

	var center_left: float = width_left + gap * 2.0
	var center_width: float = maxf(0.0, right_x - gap - center_left)
	for notice: Control in [ui.build_bar, ui.hint]:
		if not notice.visible:
			continue
		var width: float = minf(600.0 if notice == ui.build_bar else 440.0, center_width)
		notice.size = Vector2(width, 0.0)
		var at := Vector2(center_left + (center_width - width) / 2.0, maxf(top, bottom - notice.size.y))
		notice.position = _clear_sell_popover(Rect2(at, notice.size), sell_popover)
		bottom = notice.position.y - gap
	var want := Vector2(minf(520.0, center_width), banner.get_combined_minimum_size().y)
	var banner_rect: Rect2 = OverlayLayout.banner_rect(view, want, top, center_left - gap, right_x, [sell_popover])
	banner.responses_fit(banner_rect.size.x)
	banner.position = banner_rect.position
	banner.size = Vector2(banner_rect.size.x, 0.0)
	var r: Rect2 = banner.get_rect()
	var below_banner: float = r.end.y + gap if banner.visible and not modals else top
	if title_ceremony.visible:
		var ceremony_width: float = minf(440.0, maxf(center_width, minf(view.x - 2.0 * gap, 320.0)))
		title_ceremony.size = Vector2(ceremony_width, 0.0)
		var at := Vector2((view.x - ceremony_width) * 0.5, below_banner)
		title_ceremony.position = _clear_sell_popover(Rect2(at, title_ceremony.size), sell_popover)
	var left_top: float = top
	if combat_alert.visible:
		var needs_room: bool = ui.battle_panel.visible and bottom - below_banner < 200.0
		combat_alert.fit_width(width_left if needs_room else center_width)
		var flash: Vector2 = combat_alert.size
		if needs_room:
			combat_alert.position = _clear_sell_popover(Rect2(Vector2(gap, top), flash), sell_popover)
			left_top = combat_alert.position.y + flash.y + gap
		else:
			var x: float = clampf((view.x - flash.x) / 2.0, center_left,
				maxf(center_left, center_left + center_width - flash.x))
			var y: float = below_banner if ui.battle_panel.visible else clampf(
				(view.y - flash.y) / 2.0, below_banner, maxf(below_banner, bottom - flash.y))
			combat_alert.position = _clear_sell_popover(Rect2(Vector2(x, y), flash), sell_popover)
			below_banner = combat_alert.position.y + flash.y + gap
	var left_lane := Rect2(gap, left_top, width_left, maxf(0.0, left_bottom - left_top))
	_left_rail.position = _clear_sell_popover(left_lane, sell_popover)
	_left_rail.size = Vector2(width_left,
		minf(_left_cards.get_combined_minimum_size().y, maxf(0.0, left_bottom - _left_rail.position.y)))
	if ui.battle_panel.visible:
		var battle_width: float = minf(420.0, center_width)
		var battle_x: float = center_left + center_width - battle_width
		var battle_lane := Rect2(battle_x, below_banner, battle_width, maxf(0.0, bottom - below_banner))
		battle_lane.position = _clear_sell_popover(battle_lane, sell_popover)
		battle_lane.size.y = maxf(0.0, bottom - battle_lane.position.y)
		ui.battle_panel.fit_map_band(battle_lane)
	return r


func _clear_sell_popover(area: Rect2, popover: Rect2) -> Vector2:
	return Vector2(area.position.x, popover.end.y + UiTheme.GAP) if area.intersects(popover) else area.position


## Space: select your army and centre the camera on it (issue #144). Early
## game that is always the one army; after Military Intelligence each press
## cycles to the next formed army. Never issues an order, so Return / Recall
## and every other order button stay on the command panel.
func select_army() -> Army:
	if not Game.campaign.allows("military"):
		return null
	var current: int = int(ui.selection.get("army", -1)) if ui.selection.get("kind", "") == "own_army" else -1
	var a: Army = ActionCatalog.primary_army(current)
	if a == null:
		Game.log_event("No army yet: train units at the Military or Siege Workshop")
		return null
	ui.select(ActionCatalog.sel_army(a.id))
	camera_rig.focus(a.world_pos if a.off_road else a.position(Game.roads))
	return a


## Period: jump the camera to the most recent battle (else home).
func focus_latest_battle() -> void:
	for i: int in range(Game.engagements.size() - 1, -1, -1):
		var e: Engagement = Game.engagements[i]
		if Game.engagement_visible(e, Game.PLAYER_TOWN):
			camera_rig.focus(e.center)
			ui.open_battle_panel(e.id)
			return
	if Game.has_latest_battle:
		camera_rig.focus(Game.latest_battle_pos)
	else:
		focus_player()


func toggle_pause() -> void:
	if Game.match_over:
		return
	Game.paused = not Game.paused
	Game.speed_changed.emit(Game.speed)


## Global keys (docs 2.5 + PHASE_C_ADDENDUM). Selection actions (A R O W H
## B X, U I, R C L T G V, ...) live in ActionCatalog.ACTIONS and only fire
## for the selection whose grid shows them; no key is in both maps and the
## camera pans with arrows / edge-scroll / middle-drag only.
const HOTKEYS := Keybinds.DEFAULT_GLOBAL


## Home: reset the zoom and centre on the home town.
func focus_home() -> void:
	camera_rig.call("reset_distance")
	focus_player()


## F: centre on the selection (army, site), else on the home town.
func focus_selection() -> void:
	var sel: Dictionary = ui.selection
	var a: Army = Game.army(int(sel.get("army", -1)))
	if Game.army_visible(a, Game.PLAYER_TOWN):
		camera_rig.focus(a.position(Game.roads))
	elif sel.get("kind", "none") != "none" and Game.roads.nodes.has(String(sel.get("site", ""))):
		camera_rig.focus(Game.roads.position_of(sel["site"]))
	else:
		focus_player()


## F1 by default opens the keyboard shortcut list.
func toggle_hotkeys() -> void:
	ui.toggle_hotkey_overlay()


## Esc: pop-up, target mode, selection, then the menu.
func back_out() -> void:
	if not ui.back_out():
		ui.call("_toggle", ui.menu_popup)


## Runs the action bound to `keycode`. False when the key is unbound.
func run_hotkey(keycode: int) -> bool:
	var action: String = Keybinds.global_action(keycode)
	if action.is_empty():
		return false
	if action.begins_with("speed_"):
		# Plain 1/2/3 behave like the top-bar speed buttons: they resume play.
		Game.paused = false
		Game.set_speed(Game.SPEEDS[int(action.substr(6)) - 1])
	elif action == "select_army":
		select_army()
	else:
		call(action)
	return true


## What a left-click on the map selects (C2): an own plot / wall tile, an
## army, an own building, a site, else nothing (the capital's summary).
## Issue #232: a build plot or wall tile wins over an army standing on it, so
## a garrison or a passing army never blocks the player's own town. Armies are
## still picked anywhere else (the Town Hall square, roads, enemy towns) and
## from the army cards.
func selection_at(ground: Vector3) -> Dictionary:
	var town_pick: Dictionary = {}
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		if t.owner != Game.PLAYER_TOWN or not world.sites.has(id):
			continue
		var local: Vector3 = (world.sites[id] as Node3D).to_local(ground)
		var target: String = TownVisual.target_at(t, local)
		if target != "":
			town_pick = ActionCatalog.sel_building(id, target)
			break
	if not town_pick.is_empty() and plot_click_beats_army(str(town_pick.get("target", ""))):
		return town_pick
	var army_id: int = armies.army_at(ground)
	if army_id >= 0:
		return ActionCatalog.sel_army(army_id)
	if not town_pick.is_empty():
		return town_pick
	return ActionCatalog.sel_site(world.site_at(ground))


## Issue #232: town targets that take the click even with an army on top.
static func plot_click_beats_army(target: String) -> bool:
	return Town.is_plot_target(target) or target == "wall"


## Nearest road node within `radius` of a ground point, or "".
static func road_node_at(ground: Vector3, radius: float = 14.0) -> String:
	var best: String = ""
	var best_d: float = radius
	for id: String in Game.roads.nodes:
		var p: Vector3 = Game.roads.position_of(id)
		var d: float = Vector2(ground.x, ground.z).distance_to(Vector2(p.x, p.z))
		if d < best_d:
			best_d = d
			best = id
	return best


static func road_edge_at(ground: Vector3) -> Array:
	var best: Array = []
	var nearest: float = 3.2
	for e: Array in Game.roads.edges:
		var d: float = MapScenery.segment_distance(ground, Game.roads.position_of(e[0]), Game.roads.position_of(e[1]))
		if d < nearest:
			best = e
			nearest = d
	return best


# Catch the rest of a map gesture before GUI picking, even if a finger crosses a card.
# Contacts that start on controls stay with Godot's native UI touch handling.
## Issue #217: a replay only takes speed keys (1 / 2 / 3 = 1x / 4x / 16x) and
## Space (pause). Clicks and other hotkeys would change the recorded match.
func _spectator_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: int = (event as InputEventKey).keycode
	var bar: ReplayBar = $UI.get_node_or_null("ReplayBar")
	if key in [KEY_1, KEY_2, KEY_3]:
		var s: float = Game.REPLAY_SPEEDS[key - KEY_1]
		if bar != null:
			bar.set_speed(s)
		else:
			Game.speed = s
		get_viewport().set_input_as_handled()
	elif key == KEY_SPACE:
		Game.paused = not Game.paused
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if camera_rig.presentation_active:
		return
	if event is InputEventScreenDrag and _touch.active(event.index):
		_touch.drag(event.index, event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and not event.pressed and _touch.active(event.index):
		_touch.release(event.index, event.position, event.canceled)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if camera_rig.presentation_active or (campaign_result != null and campaign_result.visible):
		return
	if Game.is_spectating():
		_spectator_input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var input: InputEventKey = event
		var key: int = input.keycode
		if input.alt_pressed or input.ctrl_pressed or input.meta_pressed:
			return
		if key == KEY_QUESTION or (key == KEY_SLASH and input.shift_pressed):
			ui.hotkey_overlay.close()
			ui.menu_popup.encyclopedia_shortcut()
			get_viewport().set_input_as_handled()
			return
		if input.shift_pressed and key != KEY_ESCAPE:
			return
		if key != KEY_ESCAPE and ui.handle_key(key):
			get_viewport().set_input_as_handled()
			return
		if run_hotkey(key):
			get_viewport().set_input_as_handled()
	elif ui.overlay_open():
		hover_card.visible = false
		# A centred modal / picker / pause menu owns the screen: do not let a
		# stray map click change the selection (and the form's target) behind it.
		return
	elif event is InputEventScreenTouch and event.pressed and not Game.match_over:
		_touch.press(event.index, event.position)
		get_viewport().set_input_as_handled()
	elif event.device == InputEvent.DEVICE_ID_EMULATION:
		# Emulated mouse clicks belong to Controls. Map taps resolve on release.
		return
	elif event is InputEventMouseMotion and ui.build_mode:
		hover_card.hide()
		var mm := event as InputEventMouseMotion
		var i: int = managed_plot_at(camera_rig.ground_at(mm.position))
		highlights.call("set_hover", i)
		ui.hover_plot(i, mm.position)
	elif event is InputEventMouseMotion and ui.pending != "":
		hover_card.hide()
		ui.hover_target(world.site_at(camera_rig.ground_at((event as InputEventMouseMotion).position)))
	elif event is InputEventMouseMotion:
		var pos: Vector2 = (event as InputEventMouseMotion).position
		var ground: Vector3 = camera_rig.ground_at(pos)
		var site_id: String = world.site_at(ground, 20.0)
		if site_id != "":
			hover_card.show_for(site_id, pos)
		else:
			hover_card.show_route(road_edge_at(ground), pos)
	elif event is InputEventMouseButton and event.pressed:
		_map_click(event.position, event.button_index)


func _map_click(at: Vector2, button: MouseButton) -> void:
	if camera_rig.presentation_active or ui.overlay_open() or Game.match_over or button not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	var ground: Vector3 = camera_rig.ground_at(at)
	if ui.build_mode:
		_build_mode_click(button, ground)
		get_viewport().set_input_as_handled()
		return
	if button == MOUSE_BUTTON_RIGHT:
		if ui.pending != "":
			ui.cancel_target()
		else:
			ui.right_click(world.site_at(ground), road_node_at(ground))
	elif ui.pending != "":
		if not ui.choose_route_waypoint(road_node_at(ground, 6.5)):
			ui.click_target(world.site_at(ground))
	else:
		ui.select(selection_at(ground))
		var battle: int = engagement_at(ground)
		if battle >= 0:
			ui.open_battle_panel(battle)


## Issue #170: visible engagement whose ring contains a ground point, or -1.
static func engagement_at(ground: Vector3) -> int:
	var radius: float = float(Defs.mil("engagement_radius"))
	for i: int in range(Game.engagements.size() - 1, -1, -1):
		var e: Engagement = Game.engagements[i]
		if Game.engagement_visible(e, Game.PLAYER_TOWN) \
				and Vector2(ground.x - e.center.x, ground.z - e.center.z).length() <= radius:
			return e.id
	return -1


## Build mode: left-click a plot picks it, right-click (or a click away from
## the plots) leaves the mode.
func _build_mode_click(button: int, ground: Vector3) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		ui.exit_build_mode()
		return
	var i: int = managed_plot_at(ground)
	if i >= 0:
		ui.pick_plot(i)
		return
	ui.exit_build_mode()
	ui.select(selection_at(ground))
