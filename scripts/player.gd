class_name Player
extends CharacterBody3D
## Third-person town leader movement: simple and readable.
##
## Movement is relative to the camera rig, which the mouse orbits around the
## player. The visual body turns to face the direction the player is moving and
## plays a walk or run cycle from the horizontal speed.
##
## Left-click uses the camera-centre target with the sword sheathed and
## slashes with the sword drawn. E uses Interactables in either stance and
## also falls back to the nearest in-range candidate when the ray misses.

const DROPPED_LOG_SCENE: PackedScene = preload("res://scenes/props/dropped_log.tscn")
const DROPPED_STONE_SCENE: PackedScene = preload("res://scenes/props/stone_chunk.tscn")
const IRON_ORE_SCENE: PackedScene = preload("res://scenes/props/iron_ore_chunk.tscn")
const TOOL_SCENE: PackedScene = preload("res://scenes/props/tool_pickup.tscn")
const INGOT_SCENE: PackedScene = preload("res://scenes/props/iron_ingot.tscn")
const WEAPON_CRATE_SCENE_PATH: String = "res://scenes/props/weapon_crate.tscn"
## How long the mining strike swing holds the chopping pose after each hit.
## Left-click's forward arm swing reuses this same pose and timer.
const MINING_SWING_SECONDS: float = 0.22
## How far above an interactable's `interact_position()` the "Click" hint floats.
const HIGHLIGHT_HEIGHT: float = 0.4
const SLASH_STEP_SPEED: float = 1.4

@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
@export var turn_speed: float = 10.0
@export var gravity: float = 18.0
@export_range(0.6, 0.8, 0.01, "suffix:m") var jump_height: float = 0.7
@export var mouse_sensitivity: float = 0.0025
@export var min_pitch_degrees: float = -40.0
@export var max_pitch_degrees: float = 70.0
@export var fall_reset_y: float = -15.0
## How many logs the player can carry at once.
@export var carry_capacity: int = 1
## Sheathed click and mining keep their 0.35 s shared cooldown.
@export_range(0.05, 2.0, 0.01, "or_greater", "suffix:s") var swing_cooldown: float = 0.35
## Drawn clicks use a 0.45 s cooldown to give each slash time to recover.
@export_range(0.05, 2.0, 0.01, "or_greater", "suffix:s") var sword_swing_cooldown: float = 0.45

@export_group("Combat")
## Maximum HP restored when the leader gets back up at the hall.
@export_range(1, 100, 1, "or_greater") var max_hp: int = 50
## Damage per hostile body touched by a drawn sword slash.
@export_range(1, 100, 1, "or_greater") var sword_damage: int = 8
## Seconds the leader is down before respawning at the hall.
@export_range(0.1, 30.0, 0.1, "or_greater", "suffix:s") var knockdown_seconds: float = 5.0

@onready var camera_rig: Node3D = $CameraRig
@onready var camera_pitch: Node3D = $CameraRig/CameraPitch
@onready var camera: Camera3D = $CameraRig/CameraPitch/SpringArm3D/Camera3D
@onready var visual: CharacterVisual = $Visual
@onready var pickup_sound: AudioStreamPlayer3D = $PickupSound
@onready var place_sound: AudioStreamPlayer3D = $PlaceSound
@onready var use_sound: AudioStreamPlayer3D = $UseSound

## True only once the sword has fully finished drawing. Fires `sword_drawn_changed`.
var is_sword_drawn: bool:
	get: return visual.is_sword_drawn

signal sword_drawn_changed(is_drawn: bool)
## Fired at the start of an accepted sword slash.
signal swing()
## Fired once per damageable body touched by each slash. Listeners own any reaction.
signal sword_hit(target: PhysicsBody3D)

## What the leader has in their hands. Only one kind is carried at a time.
enum Carried { NONE, LOG, STONE, PLANK, SLAB, IRON_ORE, INGOT, TOOL, WEAPON, GOLD_POUCH }

var spawn_position: Vector3
var respawn_position: Vector3
var combatant: Combatant
var is_knocked_down: bool:
	get: return combatant != null and combatant.health.is_dead()
var carried: Carried = Carried.NONE
var carried_count: int = 0
var weapon_kind: WeaponType.Kind:
	get:
		return _weapon_kind
var carried_wood: int:
	get:
		return carried_count if carried == Carried.LOG else 0
var carried_stone: int:
	get:
		return carried_count if carried == Carried.STONE else 0
var carried_planks: int:
	get:
		return carried_count if carried == Carried.PLANK else 0
var carried_slabs: int:
	get:
		return carried_count if carried == Carried.SLAB else 0
var interactor: Interactor = Interactor.new()
## Set by `Town`. While its ghost is out, click / E confirm placement unless
## aimed at a build-board control, and `cancel_build` (right-click / Q) cancels.
var placement: BuildPlacer
## Negative while idle; counts up through `MINING_SWING_SECONDS` after a strike.
var _mining_swing_time: float = -1.0
## Counts down after every click-triggered swing or sword attack.
var _swing_cooldown_remaining: float = 0.0
var _highlight_label: Label3D
var _weapon_kind: WeaponType.Kind = WeaponType.Kind.NONE
var _knockdown_remaining: float = 0.0
var _fall_tween: Tween


func _ready() -> void:
	spawn_position = global_position
	respawn_position = spawn_position
	combatant = Combatant.new(global_position, Combatant.Faction.TOWN, max_hp)
	combatant.health.died.connect(_knock_down)
	add_child(CombatFeedback.new(combatant.health, visual))
	visual.run_threshold = (walk_speed + sprint_speed) * 0.5
	visual.sword_drawn_changed.connect(func(is_drawn: bool) -> void: sword_drawn_changed.emit(is_drawn))
	visual.sword.attacker = self
	visual.sword.sword_hit.connect(func(target: PhysicsBody3D) -> void: sword_hit.emit(target))
	sword_hit.connect(_damage_hostile)
	_highlight_label = _build_highlight_label()
	add_child(_highlight_label)


func _build_highlight_label() -> Label3D:
	var label := Label3D.new()
	label.text = "Click"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.double_sided = true
	label.font_size = 32
	label.outline_size = 10
	label.modulate = Color(1.0, 0.95, 0.75)
	label.visible = false
	return label


func _unhandled_input(event: InputEvent) -> void:
	if is_knocked_down and not event.is_action_pressed("ui_cancel"):
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		camera_rig.rotate_y(-motion.relative.x * mouse_sensitivity)
		var pitch_min := deg_to_rad(min_pitch_degrees)
		var pitch_max := deg_to_rad(max_pitch_degrees)
		camera_pitch.rotation.x = clampf(
			camera_pitch.rotation.x - motion.relative.y * mouse_sensitivity, pitch_min, pitch_max
		)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("cancel_build") and placement != null and placement.is_active():
		placement.cancel()
	elif event.is_action_pressed("draw_sword") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		try_draw_sword()
	elif event.is_action_pressed("sheathe_sword") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		visual.try_sheathe_sword()


func movement_direction() -> Vector3:
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis := camera_rig.global_transform.basis
	var forward := Vector3(basis.z.x, 0.0, basis.z.z).normalized()
	var right := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	var direction := right * input_vector.x + forward * input_vector.y
	if direction.length() > 1.0:
		direction = direction.normalized()
	return direction


func _physics_process(delta: float) -> void:
	if is_knocked_down:
		velocity.y = 0.0 if is_on_floor() else velocity.y - gravity * delta
		move_and_slide()
		advance_knockdown(delta)
		return
	var direction := movement_direction()
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed

	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

	if is_on_floor():
		if Input.is_action_just_pressed("jump"):
			# move_and_slide uses this velocity for the entire first step.
			velocity.y = sqrt(2.0 * gravity * jump_height) - gravity * delta * 0.5
		else:
			velocity.y = 0.0
			var step: Vector3 = visual.global_basis.z * SLASH_STEP_SPEED * visual.sword.step_weight
			velocity.x += step.x
			velocity.z += step.z
	else:
		velocity.y -= gravity * delta

	move_and_slide()

	if direction.length() > 0.01:
		var target_angle := atan2(direction.x, direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_angle, delta * turn_speed)
	_update_mining_swing(delta)
	reset_if_fallen()
	visual.update_motion(horizontal_speed(), delta, not is_on_floor())
	var nudge: Vector2 = visual.sword.camera_nudge
	camera.h_offset = nudge.x
	camera.v_offset = nudge.y

	_swing_cooldown_remaining = maxf(0.0, _swing_cooldown_remaining - delta)
	interactor.update_target(self, get_viewport().get_camera_3d())
	_update_highlight()
	if Input.is_action_just_pressed("interact"):
		try_interact()
	elif Input.is_action_pressed("interact"):
		_try_interact_held(delta)
	_handle_use_input()


func _damage_hostile(target: PhysicsBody3D) -> void:
	if target.is_in_group(&"damageable") and target.is_in_group(&"hostile") \
			and target.has_method("receive_sword_hit"):
		target.call("receive_sword_hit", sword_damage)


func _knock_down() -> void:
	_knockdown_remaining = knockdown_seconds
	velocity = Vector3.ZERO
	visual.force_sheathe_sword()
	visual.chopping = false
	_mining_swing_time = -1.0
	_swing_cooldown_remaining = 0.0
	_highlight_label.hide()
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	if placement != null and placement.is_active():
		placement.cancel()
	_fall_tween = create_tween()
	_fall_tween.tween_property(visual.rig, "rotation:z", PI * 0.47, 0.25)


func advance_knockdown(delta: float) -> void:
	if not is_knocked_down or delta <= 0.0 or not is_finite(delta):
		return
	_knockdown_remaining -= delta
	if _knockdown_remaining > CombatSim.TIME_EPSILON:
		return
	_fall_tween.kill()
	visual.rig.rotation.z = 0.0
	global_position = respawn_position
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	combatant.position = global_position
	combatant.health.restore_full()


## The first left-click while the mouse is uncaptured only captures it; it
## must not swing or interact, including in the web / pointer-lock export.
func _handle_use_input() -> void:
	if not Input.is_action_just_pressed("use"):
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	try_use()


func _update_highlight() -> void:
	var target: Node = interactor.ray_target
	if target == null:
		_highlight_label.visible = false
		return
	_highlight_label.visible = true
	_highlight_label.global_position = Interactable.position_of(target) + Vector3.UP * HIGHLIGHT_HEIGHT


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func reset_if_fallen() -> void:
	if global_position.y < fall_reset_y:
		global_position = spawn_position
		velocity = Vector3.ZERO


func is_carrying() -> bool:
	return carried != Carried.NONE and carried_count > 0


func can_carry_more() -> bool:
	return carried_count < carry_capacity and carried in [Carried.NONE, Carried.LOG]


## Carrying wood or stone takes both hands, so drawing is blocked while
## carrying and the wheel input is simply ignored (nothing is dropped for this).
func try_draw_sword() -> bool:
	if is_knocked_down or is_carrying():
		return false
	return visual.try_draw_sword()


## Called by an `Interactable` ground log or pile when the player takes one.
func pick_up_log() -> void:
	_pick_up(Carried.LOG)


## Called by an `Interactable` pile (or the player's own drop) to let go of
## one log. Returns how many were actually dropped (0 with empty hands).
func drop_log() -> int:
	return _drop(Carried.LOG)


## Called by the lumber yard's plank rack when the player takes a plank.
func pick_up_plank() -> void:
	_pick_up(Carried.PLANK)


## Returns how many planks were actually dropped (0 when not holding one).
func drop_plank() -> int:
	return _drop(Carried.PLANK)


## Called by the masonhouse's slab rack (or a dropped slab) when the player takes a slab.
func pick_up_slab() -> void:
	_pick_up(Carried.SLAB)


## Returns how many slabs were actually dropped (0 when not holding one).
func drop_slab() -> int:
	return _drop(Carried.SLAB)


## Called by a `MineableRock`'s chunk, or a ground chunk, when the player
## takes one. Reuses the log carry pose with a stone mesh.
func pick_up_stone() -> void:
	_pick_up(Carried.STONE)


## Returns how many chunks were actually dropped (0 with empty hands).
func drop_stone() -> int:
	return _drop(Carried.STONE)


func pick_up_iron_ore() -> void:
	_pick_up(Carried.IRON_ORE)


func drop_iron_ore() -> int:
	return _drop(Carried.IRON_ORE)


func pick_up_ingot() -> void:
	_pick_up(Carried.INGOT)


func drop_ingot() -> int:
	return _drop(Carried.INGOT)


func pick_up_tool() -> void:
	_pick_up(Carried.TOOL)


func drop_tool() -> int:
	return _drop(Carried.TOOL)


func pick_up_weapon(kind: WeaponType.Kind) -> bool:
	if kind == WeaponType.Kind.NONE or not CarryItem.can_pick_up(self):
		return false
	_weapon_kind = kind
	_pick_up(Carried.WEAPON)
	return true


func drop_weapon() -> WeaponType.Kind:
	if _drop(Carried.WEAPON) == 0:
		return WeaponType.Kind.NONE
	var kind: WeaponType.Kind = _weapon_kind
	_weapon_kind = WeaponType.Kind.NONE
	return kind


func pick_up_gold_pouch() -> void:
	_pick_up(Carried.GOLD_POUCH)


func drop_gold_pouch() -> int:
	return _drop(Carried.GOLD_POUCH)


func _pick_up(kind: Carried) -> void:
	if not can_carry_more() or (is_carrying() and carried != kind):
		return
	carried = kind
	carried_count += 1
	_show_carried()
	visual.force_sheathe_sword()
	pickup_sound.play()


func _drop(kind: Carried) -> int:
	if carried != kind or carried_count <= 0:
		return 0
	carried_count -= 1
	if carried_count == 0:
		carried = Carried.NONE
	_show_carried()
	place_sound.play()
	return 1


func _show_carried() -> void:
	visual.carrying = is_carrying()
	# A cut slab reuses the stone carry mesh: a grey block in both hands.
	visual.carrying_stone = carried == Carried.STONE or carried == Carried.SLAB
	visual.carrying_plank = carried == Carried.PLANK
	visual.carrying_tool = carried == Carried.TOOL
	visual.carrying_weapon = carried == Carried.WEAPON
	visual.carrying_gold_pouch = carried == Carried.GOLD_POUCH
	match carried:
		Carried.IRON_ORE:
			visual.iron_cargo = CharacterVisual.IronCargo.ORE
		Carried.INGOT:
			visual.iron_cargo = CharacterVisual.IronCargo.INGOT
		_:
			visual.iron_cargo = CharacterVisual.IronCargo.NONE


## Called by a `MineableRock` on every landed strike; mining takes both hands
## just like picking up wood, so it auto-sheathes the sword too. Shares the
## click swing's cooldown so holding `E` on a rock cannot out-pace clicking.
func play_mining_strike() -> void:
	visual.force_sheathe_sword()
	_mining_swing_time = 0.0
	_swing_cooldown_remaining = swing_cooldown


func _update_mining_swing(delta: float) -> void:
	if _mining_swing_time < 0.0:
		return
	_mining_swing_time += delta
	visual.chopping = true
	visual.chop_swing = clampf(_mining_swing_time / MINING_SWING_SECONDS, 0.0, 1.0)
	if _mining_swing_time >= MINING_SWING_SECONDS:
		_mining_swing_time = -1.0
		visual.chopping = false


## The HUD prompt for whatever `E` would currently do, or "" when there is
## nothing to do.
func current_prompt_text() -> String:
	if is_knocked_down:
		return ""
	var target: Node = interactor.current_target
	if _placement_takes(target):
		return placement.prompt_text()
	if target != null:
		return target.call("prompt_text", self) as String
	if carried_stone > 0:
		return "[Click / E] Drop stone"
	if carried_planks > 0:
		return "[Click / E] Drop plank"
	if carried_slabs > 0:
		return "[Click / E] Drop slab"
	if carried == Carried.IRON_ORE:
		return "[Click / E] Drop iron ore"
	if carried == Carried.INGOT:
		return "[Click / E] Drop ingot"
	if carried == Carried.TOOL:
		return "[Click / E] Drop tool"
	if carried == Carried.WEAPON:
		return "[Click / E] Drop %s crate" % WeaponType.label(weapon_kind)
	if carried == Carried.GOLD_POUCH:
		return "[Click / E] Drop gold pouch"
	return "[Click / E] Drop log" if is_carrying() else ""


## True when a press aimed at `target` should confirm the placement ghost.
func _placement_takes(target: Node) -> bool:
	if placement == null or not placement.is_active():
		return false
	return target == null or not target.has_method("is_build_control")


func try_interact() -> void:
	if is_knocked_down:
		return
	var target: Node = interactor.current_target
	if _placement_takes(target):
		placement.confirm(self)
		return
	if target != null:
		target.call("interact", self)
		return
	if is_carrying():
		_drop_at_feet()


## Drawn clicks slash. Sheathed clicks use the camera ray and can drop items.
func try_use() -> void:
	if is_knocked_down or _swing_cooldown_remaining > 0.0:
		return
	if visual.sword.state != Sword.State.SHEATHED:
		if not is_carrying() and visual.play_sword_swing():
			_swing_cooldown_remaining = sword_swing_cooldown
			swing.emit()
		return
	_swing_cooldown_remaining = swing_cooldown
	var target: Node = interactor.ray_target
	if _placement_takes(target):
		placement.confirm(self)
		return
	_play_swing()
	if target != null:
		target.call("interact", self)
	elif is_carrying():
		_drop_at_feet()

## The shared forward arm swing: reuses the same pose/timer as a mining
## strike (see `MINING_SWING_SECONDS`) so rock strikes and the unarmed click
## use fold into one leader animation instead of two.
func _play_swing() -> void:
	_mining_swing_time = 0.0
	use_sound.play()


## While `E` is held, a target that supports continuous strikes (a
## `MineableRock`) keeps hitting at its own cooldown; tap-to-pick-up targets
## do not define this method, so holding `E` over them is a no-op.
func _try_interact_held(delta: float) -> void:
	var target: Node = interactor.current_target
	if _placement_takes(target):
		return
	if target != null and target.has_method("interact_held"):
		target.call("interact_held", self, delta)


func _drop_at_feet() -> void:
	var ground: Dictionary = CarryItem.ground_below(self, fall_reset_y)
	if ground.is_empty():
		return
	if carried == Carried.WEAPON:
		var crate_scene: PackedScene = load(WEAPON_CRATE_SCENE_PATH) as PackedScene
		var crate: WeaponCrate = crate_scene.instantiate() as WeaponCrate
		crate.kind = drop_weapon()
		get_parent().add_child(crate)
		crate.global_position = ground["position"]
		return
	var pickup_scene: PackedScene
	match carried:
		Carried.STONE:
			pickup_scene = DROPPED_STONE_SCENE
		Carried.IRON_ORE:
			pickup_scene = IRON_ORE_SCENE
		Carried.INGOT:
			pickup_scene = INGOT_SCENE
		Carried.TOOL:
			pickup_scene = TOOL_SCENE
		Carried.GOLD_POUCH:
			pickup_scene = load(GoldPouch.SCENE_PATH) as PackedScene
	if pickup_scene != null and _drop(carried) > 0:
		var pickup: Node3D = pickup_scene.instantiate() as Node3D
		get_parent().add_child(pickup)
		pickup.global_position = ground["position"]
		return
	if carried_slabs > 0:
		if drop_slab() <= 0:
			return
		var dropped_slab: DroppedLog = DROPPED_LOG_SCENE.instantiate() as DroppedLog
		dropped_slab.slab = true
		get_parent().add_child(dropped_slab)
		dropped_slab.global_position = ground["position"]
		return
	var dropping_plank: bool = carried_planks > 0
	if (drop_plank() if dropping_plank else drop_log()) <= 0:
		return
	var dropped: DroppedLog = DROPPED_LOG_SCENE.instantiate() as DroppedLog
	dropped.plank = dropping_plank
	get_parent().add_child(dropped)
	dropped.global_position = ground["position"]
