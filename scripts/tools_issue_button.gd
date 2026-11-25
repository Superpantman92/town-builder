class_name ToolsIssueButton
extends StaticBody3D
## Pays once for the roster's improved chop and mine strikes.

const ISSUED_COLOR: Color = Color(0.32, 0.72, 0.39)

@export_range(1, 100, 1, "or_greater") var tool_cost: int = HubEconomy.DEFAULT_TOOLS_ISSUE_COST

@onready var _cap: MeshInstance3D = $Cap
@onready var _label: Label3D = $Label

var _economy: HubEconomy


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(economy: HubEconomy) -> void:
	_economy = economy
	economy.board_changed.connect(_refresh)
	_refresh(economy.board_snapshot())


func can_interact(actor: Node) -> bool:
	return is_visible_in_tree() and _economy != null and actor is Player


func prompt_text(_actor: Node) -> String:
	if _economy.tools_issued:
		return "Tools already issued (+25% worker chop and mine speed)"
	if _economy.hub_tools < tool_cost:
		return "Tools issued needs %d tools (%d available)" % [tool_cost, _economy.hub_tools]
	return "[Click / E] Issue tools (%d tools, +25%% worker chop and mine speed)" % tool_cost


func interact(actor: Node) -> void:
	if can_interact(actor):
		_economy.try_issue_tools(tool_cost)


func _refresh(_snapshot: HubStockSnapshot) -> void:
	if _economy.tools_issued:
		_cap.position.z = 0.027
		_cap.material_override = BuildPalette.material(ISSUED_COLOR)
		_label.modulate = Color(0.66, 1.0, 0.68)
