class_name Atmosphere
extends Node3D
## Issue #177: applies the cosmetic day / night cycle (DayNight) and the
## winter look to the match scene. Lighting: the Sun, the environment's
## ambient light and the procedural sky. At night small glowing windows and
## gate torches light every town (one MultiMesh; none on Low). During the
## Winter world event the shared grass, roof and pine materials fade toward
## snow and the sky cools; they fade back when it ends. Low updates once a
## second and leaves the sky alone. Gameplay-neutral: nothing reads this.

var sun: DirectionalLight3D
var environment: Environment
var sky_material: ProceduralSkyMaterial
## The map builder (sites by id), for light positions.
var world: Node3D
var camera_rig: CameraRig
## 0..1 how wintry the map looks right now (fades toward winter_target).
var winter_amount: float = 0.0
var winter_target: float = 0.0
## Last applied lighting (tests).
var applied: Dictionary = {}
var lights: MultiMeshInstance3D
var lights_material: StandardMaterial3D
var _timer: float = 0.0
## material -> original albedo, for the winter tint.
var _tinted: Dictionary = {}
var _base_sun_color: Color = Color(1, 0.93, 0.8)
var _base_sun_energy: float = 0.9
var _base_ambient_color: Color = Color(1, 0.95, 0.85)
var _base_ambient_energy: float = 0.3
var _base_sky: Array[Color] = []
var _lights_dirty: bool = true
var _preview_phase: float = -1.0
var _preview_sun_rotation: Vector3
var _preview_sky: Array[Color] = []

const TownVisual := preload("res://scripts/world/town_visual.gd")
const BLOOM_DISTANCE := 135.0


func _ready() -> void:
	name = "Atmosphere"
	var root: Node = get_parent()
	if sun == null and root != null:
		sun = root.get_node_or_null("Sun") as DirectionalLight3D
	if environment == null and root != null:
		var we: WorldEnvironment = root.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null:
			environment = we.environment
	if sun != null:
		_base_sun_color = sun.light_color
		_base_sun_energy = sun.light_energy
	if environment != null:
		_base_ambient_color = environment.ambient_light_color
		_base_ambient_energy = environment.ambient_light_energy
		if environment.sky != null:
			sky_material = environment.sky.sky_material as ProceduralSkyMaterial
	if sky_material != null:
		_base_sky = [sky_material.sky_top_color, sky_material.sky_horizon_color]
	lights_material = StandardMaterial3D.new()
	lights_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lights_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lights_material.albedo_color = Color(1.0, 0.72, 0.32, 0.0)
	lights = MultiMeshInstance3D.new()
	lights.name = "NightLights"
	lights.material_override = lights_material
	lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lights)
	winter_target = 1.0 if Game.world_events.is_active("winter") else 0.0
	winter_amount = winter_target
	Game.world_event_started.connect(_on_event)
	Game.world_event_ended.connect(_on_event)
	Game.build_finished.connect(_mark_lights)
	Game.site_captured.connect(_mark_lights)
	Game.match_started.connect(_on_match_started)
	Settings.changed.connect(_mark_lights)
	Settings.changed.connect(_apply_preset)
	_apply_preset()
	set_winter_amount(winter_amount)
	apply_now()


func _exit_tree() -> void:
	# The tinted materials are shared caches: never leave the next match snowy.
	set_winter_amount(0.0)
	for s: Signal in [Game.world_event_started, Game.world_event_ended]:
		if s.is_connected(_on_event):
			s.disconnect(_on_event)
	for s: Signal in [Game.build_finished, Game.site_captured, Settings.changed]:
		if s.is_connected(_mark_lights):
			s.disconnect(_mark_lights)
	if Settings.changed.is_connected(_apply_preset):
		Settings.changed.disconnect(_apply_preset)
	if Game.match_started.is_connected(_on_match_started):
		Game.match_started.disconnect(_on_match_started)


func _apply_preset() -> void:
	apply_presentation(environment, sun)
	_update_bloom()


func _update_bloom() -> void:
	if environment != null and camera_rig != null:
		var enabled: bool = Settings.graphics_quality == Settings.GraphicsQuality.HIGH and camera_rig.distance < BLOOM_DISTANCE
		if environment.glow_enabled != enabled:
			environment.glow_enabled = enabled


## Compatibility uses depth fog and the renderer's lightweight glow pass.
## CameraRig retains ownership of when and how far shadows render.
static func apply_presentation(env: Environment, light: DirectionalLight3D, title: bool = false) -> void:
	var detail: bool = Settings.graphics_quality > Settings.GraphicsQuality.LOW
	var high: bool = Settings.graphics_quality == Settings.GraphicsQuality.HIGH
	if light != null:
		light.shadow_blur = 1.2 if high else 1.08
		light.shadow_opacity = 0.72 if detail else 1.0
	if env == null:
		return
	env.fog_enabled = detail
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("#b8bba2") if title else Color("#b8c8b5")
	env.fog_depth_begin = 65.0 if title else 110.0
	env.fog_depth_end = 190.0 if title else 400.0
	env.fog_density = 0.34 if high else 0.24
	env.fog_sky_affect = 0.18
	env.glow_enabled = high
	env.glow_intensity = 0.24
	env.glow_hdr_threshold = 0.88
	env.glow_bloom = 0.035
	env.adjustment_enabled = detail
	env.adjustment_contrast = 1.035 if high else 1.02
	env.adjustment_saturation = 1.06 if high else 1.035


func _on_event(e: Dictionary) -> void:
	if String(e.get("kind", "")) == "winter":
		winter_target = 1.0 if Game.world_events.is_active("winter") else 0.0
		if Settings.reduce_motion:
			set_winter_amount(winter_target)


func _on_match_started() -> void:
	winter_target = 0.0
	set_winter_amount(0.0)
	_lights_dirty = true


func _mark_lights(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	_lights_dirty = true


func _process(delta: float) -> void:
	_update_bloom()
	var fade_s: float = float(DayNight.section("winter").get("fade_s", 4.0))
	if winter_amount != winter_target:
		set_winter_amount(move_toward(winter_amount, winter_target, delta / maxf(fade_s, 0.01)))
	_timer += delta
	var every: float = float(DayNight.section("day_night").get("low_update_s", 1.0)) \
		if Settings.graphics_quality == Settings.GraphicsQuality.LOW else 0.1
	if _timer >= every:
		_timer = 0.0
		apply_now()


## A camera preview owns the lighting until cleared with a negative phase.
func set_preview_phase(value: float) -> void:
	var was_previewing: bool = _preview_phase >= 0.0
	_preview_phase = value
	if value >= 0.0 and not was_previewing:
		if sun != null:
			_preview_sun_rotation = sun.rotation
		if sky_material != null:
			_preview_sky = [sky_material.sky_top_color, sky_material.sky_horizon_color, sky_material.ground_horizon_color]
	if sun != null and (was_previewing or value >= 0.0):
		sun.rotation = _preview_sun_rotation
		if value >= 0.0:
			sun.rotation.x = -lerpf(9.0, 65.0, pow(maxf(0.0, -cos(TAU * value)), 0.6)) * PI / 180.0
			sun.rotation.y += lerpf(-1.2, 1.2, value)
	if was_previewing and value < 0.0 and not _preview_sky.is_empty():
		sky_material.sky_top_color = _preview_sky[0]
		sky_material.sky_horizon_color = _preview_sky[1]
		sky_material.ground_horizon_color = _preview_sky[2]
		_preview_sky.clear()
	apply_now()


## Lighting for the current clock, quality and winter (also from tests).
func apply_now() -> void:
	var low: bool = Settings.graphics_quality == Settings.GraphicsQuality.LOW
	var preview: bool = _preview_phase >= 0.0
	var phase: float = _preview_phase if preview else DayNight.phase(Game.clock)
	var p: Dictionary = DayNight.params(phase) if preview or Settings.day_night else {}
	var night: float = DayNight.night_at(phase) if preview else DayNight.night_amount(Game.clock)
	var change_sky: bool = sky_material != null and (preview or not low)
	var w: Dictionary = DayNight.section("winter")
	var sun_energy: float = float(p.get("sun", _base_sun_energy)) * lerpf(1.0, float(w.get("sun_mult", 0.92)), winter_amount)
	var sun_color: Color = p.get("sun_color", _base_sun_color)
	if not low:
		sun_color = sun_color.lerp(Color("#ffd2a1"), 0.17 * (1.0 - night))
	var amb_color: Color = p.get("ambient_color", _base_ambient_color)
	var amb_energy: float = float(p.get("ambient", _base_ambient_energy))
	if sun != null:
		sun.light_energy = sun_energy
		sun.light_color = sun_color
	if environment != null:
		environment.ambient_light_color = amb_color
		environment.ambient_light_energy = amb_energy
		if not low:
			environment.fog_light_color = Color("#b8c8b5").lerp(Color("#23354a"), night * 0.83)
	var sky_mix: float = winter_amount * float(w.get("sky_mix", 0.35))
	var sky_tint := Color(String(w.get("sky_tint", "#c8d4e6")))
	var top: Color = p.get("sky_top", _base_sky[0] if not _base_sky.is_empty() else Color.SKY_BLUE)
	var horizon: Color = p.get("sky_horizon", _base_sky[1] if _base_sky.size() > 1 else Color.WHITE)
	# Low keeps the sky as authored (no per-update sky change).
	if change_sky:
		sky_material.sky_top_color = top.lerp(sky_tint, sky_mix)
		sky_material.sky_horizon_color = horizon.lerp(sky_tint, sky_mix)
		sky_material.ground_horizon_color = sky_material.sky_horizon_color
	var lit: bool = night >= float(DayNight.section("day_night").get("lights_on_below", 0.45)) and light_count() > 0
	if _lights_dirty and lit:
		rebuild_lights()
	lights.visible = lit
	lights_material.albedo_color.a = clampf((night - 0.3) * 2.0, 0.0, 0.95)
	applied = {"sun": sun_energy, "sun_color": sun_color, "ambient": amb_energy, "night": night,
		"lights": lit, "winter": winter_amount, "sky_changed": change_sky}


## Glow points per town for the preset (windows + torches; 0 on Low).
static func light_count(quality: int = -1) -> int:
	var q: int = Settings.graphics_quality if quality < 0 else quality
	var d: Dictionary = DayNight.section("day_night")
	var torches: Array = d.get("torches_per_town", [0, 4, 6])
	var windows: Array = d.get("windows_per_town", [0, 6, 10])
	return int(torches[clampi(q, 0, torches.size() - 1)]) + int(windows[clampi(q, 0, windows.size() - 1)])


## Places the glow points: torches on the wall ring, a lit window over each
## built inside plot (up to the preset's count).
func rebuild_lights() -> void:
	_lights_dirty = false
	var pts: Array[Vector3] = []
	var q: int = Settings.graphics_quality
	var d: Dictionary = DayNight.section("day_night")
	var torches: int = int((d.get("torches_per_town", [0, 4, 6]) as Array)[q])
	var windows: int = int((d.get("windows_per_town", [0, 6, 10]) as Array)[q])
	var sites: Dictionary = world.get("sites") if world != null else {}
	for id: String in Game.town_order:
		var site: Node3D = sites.get(id, null)
		var t: Town = Game.town(id)
		if site == null or t == null:
			continue
		for i: int in torches:
			var a: float = TAU * float(i) / maxf(torches, 1)
			pts.append(site.to_global(Vector3(sin(a), 0.0, cos(a)) * (TownVisual.WALL_RADIUS + 0.8) + Vector3.UP * 2.6))
		var lit: int = 0
		for i: int in t.plots.size():
			if lit >= windows:
				break
			var plot: Dictionary = t.plots[i]
			if not bool(plot["inside"]) or String(plot["building"]) == "" or bool(plot.get("burned", false)):
				continue
			var local: Vector3 = TownVisual.plot_pos(t, i)
			pts.append(site.to_global(local + local.normalized() * 2.4 + Vector3.UP * 1.3))
			lit += 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var s := SphereMesh.new()
	s.radius = 0.32
	s.height = 0.64
	s.radial_segments = 6
	s.rings = 3
	mm.mesh = s
	mm.instance_count = pts.size()
	for i: int in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis(), pts[i]))
	lights.multimesh = mm


## Materials the winter tint reaches with the share of snow each takes.
func _winter_materials() -> Dictionary:
	var w: Dictionary = DayNight.section("winter")
	var out: Dictionary = {}
	out[MeshKit.material(Palette.GRASS)] = float(w.get("grass_mix", 0.72))
	for c: Color in [Palette.ROOF_TILE, Palette.ROOF_ORANGE]:
		out[MeshKit.material(c)] = float(w.get("roof_mix", 0.6))
	out[MeshKit.material(Palette.PINE)] = float(w.get("pine_mix", 0.35))
	# Scattered pines and rocks are MultiMeshes with the art scene's materials.
	if world != null:
		for c: Node in world.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi != null and mmi.material_override is StandardMaterial3D:
				var m: StandardMaterial3D = mmi.material_override
				var base: Color = _tinted.get(m, m.albedo_color)
				out[m] = float(w.get("pine_mix", 0.35)) if base.g > base.r else float(w.get("roof_mix", 0.6)) * 0.6
	return out


## Sets the winter look directly (0 = none, 1 = full snow).
func set_winter_amount(amount: float) -> void:
	winter_amount = clampf(amount, 0.0, 1.0)
	if is_instance_valid(world):
		world.set_snow_mix(winter_amount * float(DayNight.section("winter").get("grass_mix", 0.72)))
	var mats: Dictionary = _winter_materials()
	for m: StandardMaterial3D in mats:
		if not _tinted.has(m):
			_tinted[m] = m.albedo_color
		m.albedo_color = DayNight.winter_color(_tinted[m], winter_amount, float(mats[m]))
	if winter_amount <= 0.0:
		for m: StandardMaterial3D in _tinted:
			m.albedo_color = _tinted[m]
		_tinted.clear()
