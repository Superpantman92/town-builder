class_name StockBoard
extends StaticBody3D
## The hall's four stock sections. Their headings stay dim until the trade starts.

const WOOD: StringName = &"wood"
const STONE: StringName = &"stone"
const IRON_AND_TOOLS: StringName = &"iron_and_tools"
const TOWN: StringName = &"town"
const CRAFTS: StringName = &"crafts"
const GOLD: StringName = &"gold"

const READOUT_COLOR: Color = Color(1.0, 0.9, 0.65)
const LOCKED_COLOR: Color = Color(0.68, 0.71, 0.69)
const GOLD_COLOR: Color = Color(1.0, 0.77, 0.32)
const IRON_COLOR: Color = Color(0.66, 0.87, 1.0)
const DIM_HEADING_COLOR: Color = Color(0.48, 0.54, 0.54)

@onready var _headings: Dictionary[StringName, Label3D] = {
	WOOD: $Wood/Title,
	STONE: $Stone/Title,
	IRON_AND_TOOLS: $IronAndTools/Title,
	TOWN: $Town/Title,
}
@onready var _totals: Label3D = $Totals
@onready var _wood_racks: Label3D = $WoodRacks
@onready var _planks: Label3D = $Planks
@onready var _tools: Label3D = $Tools
@onready var _weapons: Label3D = $Weapons
@onready var _masonry: Label3D = $Masonry
@onready var _iron: Label3D = $Iron
@onready var _gold: Label3D = $Gold
@onready var _autopilot: Label3D = $Autopilot

var _economy: HubEconomy
var _highlight: Tween
var _used_sections: Dictionary[StringName, bool] = {}
var _visibility_overrides: Dictionary[StringName, bool] = {}


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(economy: HubEconomy) -> void:
	_economy = economy
	economy.board_changed.connect(_show_snapshot)
	_show_snapshot(economy.board_snapshot())


## Override the automatic first-use visibility. The override survives stock changes.
func set_section_visible(id: StringName, visible: bool) -> void:
	_visibility_overrides[id] = visible
	if _economy != null:
		_show_snapshot(_economy.board_snapshot())


func reset_section_visibility(id: StringName) -> void:
	if _visibility_overrides.erase(id) and _economy != null:
		_show_snapshot(_economy.board_snapshot())


func on_building_finished(building: Node3D) -> void:
	if building is Refinery or building is ArtisanWorkshop or building is Blacksmith:
		_used_sections[IRON_AND_TOOLS] = true
		_show_snapshot(_economy.board_snapshot())


func can_interact(_actor: Node) -> bool:
	return _economy != null


## Measure reach at the middle rail below the raised display.
func interact_position() -> Vector3:
	return to_global(Vector3(0.0, -0.57, 0.0))


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Read stock board"


func interact(_actor: Node) -> void:
	if _highlight != null:
		_highlight.kill()
	_totals.modulate = Color.WHITE
	_highlight = create_tween()
	_highlight.tween_property(_totals, "modulate", READOUT_COLOR, 0.7)


static func masonry_text(snapshot: HubStockSnapshot) -> String:
	return "Slabs %d\nMasons %s" % [snapshot.slabs.value, snapshot.mason_display]


func _show_snapshot(snapshot: HubStockSnapshot) -> void:
	var wood: bool = _show_section(WOOD, snapshot.has_yard or snapshot.planks.unlocked
		or snapshot.pile_wood > 0 or snapshot.yard_planks > 0)
	var stone: bool = _show_section(STONE, snapshot.has_masonhouse or snapshot.slabs.unlocked
		or snapshot.mason_input > 0 or snapshot.mason_output > 0 or snapshot.mason_count > 0)
	var iron_and_tools: bool = _show_section(IRON_AND_TOOLS,
		snapshot.iron.unlocked or snapshot.tools.unlocked or snapshot.weapons.unlocked)
	var town: bool = _show_section(TOWN, true)

	_planks.visible = wood
	_planks.text = "Planks %d" % snapshot.planks.value
	_planks.modulate = READOUT_COLOR if snapshot.planks.unlocked else LOCKED_COLOR
	_wood_racks.visible = wood and (snapshot.has_yard or snapshot.pile_wood > 0 or snapshot.yard_planks > 0)
	_wood_racks.text = "Logs %d/%d · Rack %d/%d" % [
		snapshot.pile_wood, snapshot.pile_capacity, snapshot.yard_planks, snapshot.yard_output_capacity,
	]

	_masonry.visible = stone
	_masonry.text = masonry_text(snapshot)
	_masonry.modulate = READOUT_COLOR if snapshot.has_masonhouse or snapshot.slabs.unlocked else LOCKED_COLOR

	_iron.visible = iron_and_tools
	_iron.text = "Iron %d" % snapshot.iron.value
	_iron.modulate = IRON_COLOR if snapshot.iron.unlocked else LOCKED_COLOR
	_tools.visible = iron_and_tools and _visibility_overrides.get(CRAFTS, true)
	_tools.text = "Tools %d" % snapshot.tools.value
	_tools.modulate = READOUT_COLOR if snapshot.tools.unlocked else LOCKED_COLOR
	_weapons.visible = _tools.visible
	_weapons.text = "Swords %d   Bows %d" % [snapshot.weapons.swords, snapshot.weapons.bows]
	_weapons.modulate = READOUT_COLOR if snapshot.weapons.unlocked else LOCKED_COLOR

	_totals.visible = town
	_totals.text = "Workers %s" % snapshot.worker_display
	_gold.visible = town and _visibility_overrides.get(GOLD, snapshot.gold.unlocked)
	_gold.text = "Gold %d" % snapshot.gold.value
	_gold.modulate = GOLD_COLOR if snapshot.gold.unlocked else LOCKED_COLOR
	_autopilot.visible = town
	_autopilot.text = "Autopilot %s" % ("ON" if snapshot.autopilot else "OFF")


func _show_section(id: StringName, used: bool) -> bool:
	if used:
		_used_sections[id] = true
	var shown: bool = _visibility_overrides.get(id, _used_sections.get(id, false))
	_headings[id].modulate = READOUT_COLOR if shown else DIM_HEADING_COLOR
	return shown
