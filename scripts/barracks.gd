class_name Barracks
extends StaticBody3D
## The finished drill shed and its physical recruitment, roster and order boards.

const RECRUIT_COLOR: Color = Color(0.23, 0.42, 0.48)
const ORDER_COLOR: Color = Color(0.42, 0.30, 0.21)
const SIEGE_RAM: PackedScene = preload("res://scenes/props/siege_ram.tscn")
const RECRUIT_KINDS: Array[ArmyRoster.Kind] = [
	ArmyRoster.Kind.FOOT, ArmyRoster.Kind.RANGED, ArmyRoster.Kind.SIEGE,
]
const UNIT_NAMES: Dictionary[ArmyRoster.Kind, String] = {
	ArmyRoster.Kind.FOOT: "Foot soldier",
	ArmyRoster.Kind.RANGED: "Ranged",
	ArmyRoster.Kind.SIEGE: "Siege",
}
const ORDER_NAMES: Dictionary[ArmyOrders.Order, String] = {
	ArmyOrders.Order.DEFEND_CENTRE: "Defend Centre",
	ArmyOrders.Order.DEFEND_PERIMETER: "Defend Perimeter",
	ArmyOrders.Order.ATTACK: "Attack",
}

@export_range(1, 24, 1) var army_cap: int = ArmyRoster.DEFAULT_CAP
@export_range(0, 100, 1, "or_greater") var foot_gold_cost: int = 50
@export_range(0, 100, 1, "or_greater") var foot_sword_cost: int = 1
@export_range(0, 100, 1, "or_greater") var ranged_gold_cost: int = 60
@export_range(0, 100, 1, "or_greater") var ranged_bow_cost: int = 1
@export_range(0, 100, 1, "or_greater") var siege_gold_cost: int = 75
@export_range(0, 100, 1, "or_greater") var siege_plank_cost: int = 5
@export_range(0, 100, 1, "or_greater") var siege_iron_cost: int = 2
@export_range(0.0, 10.0, 0.25, "or_greater", "suffix:s") var attack_wait_seconds: float = 2.0
@export_group("Combat")
## Maximum HP of a foot recruit. The attack uses the default melee profile.
@export_range(1, 100, 1, "or_greater") var foot_hp: int = 30
@export var foot_attack: CombatAttack = CombatAttack.new()
## Maximum HP of a ranged recruit. Its 12 m aggro matches its firing range.
@export_range(1, 100, 1, "or_greater") var ranged_hp: int = 20
@export var ranged_attack: CombatAttack = CombatAttack.new(4, 1.5, 12.0, 12.0)

@onready var spawn_pad: Marker3D = $SpawnPad
@onready var _collision: CollisionShape3D = $Collision
@onready var _summary: Label3D = $ArmySummary/Totals
@onready var _recruit_board: Node3D = $RecruitmentBoard
@onready var _recruit_feedback: Label3D = $RecruitmentBoard/Feedback
@onready var _orders_board: Node3D = $OrdersBoard
@onready var _order_status: Label3D = $OrdersBoard/Status
@onready var _units: Node3D = $Units

var roster: ArmyRoster
var orders: ArmyOrders
var _town: Town
var _footprint: WorkerFootprint
var _order_controls: Dictionary[ArmyOrders.Order, BarracksControl] = {}
var _unit_views: Dictionary[int, Node3D] = {}


func _ready() -> void:
	_footprint = WorkerFootprint.new(self, _collision)
	set_physics_process(false)


## The construction preview is inert. Town binds the hall's economy after the
## shared build animation releases the finished model.
func bind(town: Town) -> void:
	_town = town
	roster = ArmyRoster.new(town.sim, army_cap)
	roster.set_cost(ArmyRoster.Kind.FOOT, ArmyRoster.RecruitCost.new(foot_gold_cost, WeaponType.Kind.SWORD, foot_sword_cost))
	roster.set_cost(ArmyRoster.Kind.RANGED, ArmyRoster.RecruitCost.new(ranged_gold_cost, WeaponType.Kind.BOW, ranged_bow_cost))
	roster.set_cost(ArmyRoster.Kind.SIEGE, ArmyRoster.RecruitCost.new(siege_gold_cost,
		WeaponType.Kind.NONE, 0, siege_plank_cost, siege_iron_cost))
	for index: int in RECRUIT_KINDS.size():
		var kind: ArmyRoster.Kind = RECRUIT_KINDS[index]
		var text: String = "%s   ·   %s" % [UNIT_NAMES[kind], roster.cost_label(kind)]
		var control: BarracksControl = BarracksControl.new(text, RECRUIT_COLOR,
			_recruit_prompt.bind(kind), _recruit.bind(kind))
		control.name = ["Foot", "Ranged", "Siege"][index]
		control.position = Vector3(0.0, 0.28 - index * 0.34, 0.12)
		_recruit_board.add_child(control)
		control.open()
	roster.changed.connect(_refresh_summary)
	roster.unit_recruited.connect(_spawn_unit)
	roster.unit_removed.connect(_remove_unit)
	_setup_orders()
	_refresh_summary()
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	orders.advance(delta)
	for view: Node3D in _unit_views.values():
		if view is SoldierView:
			(view as SoldierView).sync(delta)


func _exit_tree() -> void:
	for view: Node3D in _unit_views.values():
		if view is SoldierView:
			_town.combat.remove_combatant((view as SoldierView).agent)


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)


## The solid shed ends behind the marked spawn pad.
func walk_obstacle() -> Rect2:
	var half: Vector3 = (_collision.shape as BoxShape3D).size * 0.5
	var first: Vector3 = _collision.to_global(-half)
	var last: Vector3 = _collision.to_global(half)
	return Rect2(Vector2(first.x, first.z), Vector2.ZERO).expand(Vector2(last.x, last.z))


func _setup_orders() -> void:
	var rally: Vector3 = to_global(Vector3(0.0, 0.0, 4.6))
	var hall_position: Vector3 = rally
	var perimeter_pose: Transform3D = _town.global_transform
	var guard_radius: float = 8.0
	var flag: Vector3 = rally + Vector3.BACK * 9.0
	if _town.hall != null:
		hall_position = _town.hall.global_position
	if _town.perimeter != null:
		var walls: PerimeterWalls = _town.perimeter
		perimeter_pose = walls.global_transform
		guard_radius = walls.inner_radius - 0.75
		flag = walls.gate_point(5.0)
	if _town.rally_point != null:
		rally = _town.rally_point.global_position
	if _town.attack_flag != null:
		flag = _town.attack_flag.global_position
	orders = ArmyOrders.new(_town.army_routes, roster.capacity, rally, hall_position, perimeter_pose,
		guard_radius, flag, attack_wait_seconds)
	if _town.perimeter != null:
		orders.raid_guard_point = _town.perimeter.gate_point(5.0)
	orders.changed.connect(_refresh_order)
	_town.building_finished.connect(_on_layout_changed)
	_town.construction_started.connect(_on_layout_changed)
	var index: int = 0
	for command: ArmyOrders.Order in ORDER_NAMES:
		var title: String = ORDER_NAMES[command]
		var control: BarracksControl = BarracksControl.new(title, ORDER_COLOR,
			_order_prompt.bind(command), _give_order.bind(command))
		control.name = title.to_pascal_case()
		control.position = Vector3(0.0, 0.28 - index * 0.34, 0.12)
		_orders_board.add_child(control)
		control.open()
		_order_controls[command] = control
		index += 1
	_refresh_order()


func _on_layout_changed(building: Node3D) -> void:
	if building == self:
		return
	orders.replan()


func _spawn_unit(slot: int, kind: ArmyRoster.Kind) -> void:
	var view: Node3D
	if kind == ArmyRoster.Kind.SIEGE:
		# The siege ram is a parked display. It reserves a living roster slot
		# and stays at the rally point through every order.
		view = SIEGE_RAM.instantiate() as Node3D
		view.position = _units.to_local(orders.rally_position(slot))
	else:
		var is_foot: bool = kind == ArmyRoster.Kind.FOOT
		var agent: SoldierAgent = SoldierAgent.new(spawn_pad.global_position,
			foot_hp if is_foot else ranged_hp, foot_attack if is_foot else ranged_attack)
		orders.add_soldier(slot, agent)
		_town.combat.add_combatant(agent)
		agent.health.died.connect(roster.remove.bind(slot))
		agent.facing = atan2(global_basis.z.x, global_basis.z.z)
		view = SoldierView.new(agent, kind)
		view.position = _units.to_local(agent.position)
	view.name = "%s%d" % [UNIT_NAMES[kind].to_pascal_case(), slot + 1]
	_units.add_child(view)
	_unit_views[slot] = view


func _remove_unit(slot: int) -> void:
	orders.remove_soldier(slot)
	var view: Node3D = _unit_views[slot]
	_unit_views.erase(slot)
	if view is SoldierView:
		var agent: SoldierAgent = (view as SoldierView).agent
		agent.health.died.disconnect(roster.remove.bind(slot))
		_town.combat.remove_combatant(agent)
	_units.remove_child(view)
	view.queue_free()


func _order_prompt(command: ArmyOrders.Order) -> String:
	var heading: String = ORDER_NAMES[command]
	if orders.order == command:
		return "%s — active" % heading
	return "[Click / E] %s" % heading


func _give_order(command: ArmyOrders.Order) -> String:
	orders.issue(command)
	return ""


func _refresh_order() -> void:
	for command: ArmyOrders.Order in _order_controls:
		_order_controls[command].set_active(orders.order == command)
	match orders.order:
		ArmyOrders.Order.RALLY:
			_order_status.text = "Rally point"
		ArmyOrders.Order.DEFEND_CENTRE, ArmyOrders.Order.DEFEND_PERIMETER:
			_order_status.text = "%s active" % ORDER_NAMES[orders.order]
		ArmyOrders.Order.ATTACK:
			match orders.attack_phase:
				ArmyOrders.AttackPhase.MARCHING:
					_order_status.text = "Marching to the flag"
				ArmyOrders.AttackPhase.AT_FLAG:
					_order_status.text = "Holding at the flag"
				ArmyOrders.AttackPhase.RETURNING:
					_order_status.text = "Returning to rally"


func _recruit_prompt(kind: ArmyRoster.Kind) -> String:
	var heading: String = "%s (%s)" % [UNIT_NAMES[kind], roster.cost_label(kind)]
	var problem: String = roster.recruitment_problem(kind)
	if not problem.is_empty():
		return "%s — %s" % [heading, problem]
	return "[Click / E] Recruit %s" % heading


func _recruit(kind: ArmyRoster.Kind) -> String:
	var problem: String = roster.recruit(kind)
	_recruit_feedback.text = "%s recruited" % UNIT_NAMES[kind] if problem.is_empty() else problem
	_recruit_feedback.modulate = Color(0.84, 1.0, 0.68) if problem.is_empty() else Color(1.0, 0.64, 0.54)
	return problem


func _refresh_summary() -> void:
	_summary.text = "Foot %d     Ranged %d     Siege %d     %d/%d" % [
		roster.count(ArmyRoster.Kind.FOOT), roster.count(ArmyRoster.Kind.RANGED),
		roster.count(ArmyRoster.Kind.SIEGE), roster.size(), roster.capacity,
	]
