class_name Barracks
extends StaticBody3D
## The finished drill shed and its physical recruitment, roster and order boards.

const RECRUIT_COLOR: Color = Color(0.23, 0.42, 0.48)
const RECRUIT_KINDS: Array[ArmyRoster.Kind] = [
	ArmyRoster.Kind.FOOT, ArmyRoster.Kind.RANGED, ArmyRoster.Kind.SIEGE,
]
const UNIT_NAMES: Dictionary[ArmyRoster.Kind, String] = {
	ArmyRoster.Kind.FOOT: "Foot soldier",
	ArmyRoster.Kind.RANGED: "Ranged",
	ArmyRoster.Kind.SIEGE: "Siege",
}

@export_range(1, 24, 1) var army_cap: int = ArmyRoster.DEFAULT_CAP
@export_range(0, 100, 1, "or_greater") var foot_gold_cost: int = 10
@export_range(0, 100, 1, "or_greater") var foot_sword_cost: int = 1
@export_range(0, 100, 1, "or_greater") var ranged_gold_cost: int = 12
@export_range(0, 100, 1, "or_greater") var ranged_bow_cost: int = 1
@export_range(0, 100, 1, "or_greater") var siege_gold_cost: int = 15
@export_range(0, 100, 1, "or_greater") var siege_plank_cost: int = 5
@export_range(0, 100, 1, "or_greater") var siege_iron_cost: int = 2

@onready var spawn_pad: Marker3D = $SpawnPad
@onready var _collision: CollisionShape3D = $Collision
@onready var _summary: Label3D = $ArmySummary/Totals
@onready var _recruit_board: Node3D = $RecruitmentBoard
@onready var _recruit_feedback: Label3D = $RecruitmentBoard/Feedback

var roster: ArmyRoster
var _footprint: WorkerFootprint


func _ready() -> void:
	_footprint = WorkerFootprint.new(self, _collision)


## The construction preview is inert. Town binds the hall's economy after the
## shared build animation releases the finished model.
func bind(economy: HubEconomy) -> void:
	roster = ArmyRoster.new(economy, army_cap)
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
		control.position = Vector3(0.0, 0.28 - index * 0.36, 0.12)
		_recruit_board.add_child(control)
		control.open()
	roster.changed.connect(_refresh_summary)
	_refresh_summary()


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)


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
