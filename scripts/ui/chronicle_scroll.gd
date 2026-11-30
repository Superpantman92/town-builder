class_name ChronicleScroll
extends Control
## Issue #214: the end-of-match chronicle drawn as a parchment scroll: the top
## moments (each with a small drawn vignette by kind), the realm's heroes and
## the realm's fate. Built from Game.chronicle; text via Chronicle.share_text.

const PARCHMENT := Color("#E9D8AE")
const PARCHMENT_DARK := Color("#C9B27E")
const ROD := Color("#5A3B1C")
const INK_RED := Color("#8A1F17")
const INK := Color("#3A2A14")

var _list: VBoxContainer
var _fate: Label


## A 24 px vignette for one moment kind (sword, tower, crown, coin, banner...).
class Vignette extends Control:
	var kind: String = ""

	func _init(p_kind: String = "") -> void:
		kind = p_kind
		custom_minimum_size = Vector2(24, 24)

	func _draw() -> void:
		var c := Vector2(12, 12)
		draw_circle(c, 11.0, Color(0.55, 0.42, 0.22, 0.25))
		match ChronicleScroll.motif(kind):
			"swords":
				draw_line(Vector2(5, 19), Vector2(19, 5), INK, 2.0)
				draw_line(Vector2(5, 5), Vector2(19, 19), INK, 2.0)
				draw_line(Vector2(4, 14), Vector2(10, 20), INK_RED, 2.0)
				draw_line(Vector2(14, 20), Vector2(20, 14), INK_RED, 2.0)
			"tower":
				draw_rect(Rect2(7, 8, 10, 12), INK)
				for x: int in [7, 11, 15]:
					draw_rect(Rect2(x, 5, 2, 3), INK)
				draw_rect(Rect2(11, 14, 2, 6), PARCHMENT)
			"crown":
				draw_colored_polygon(PackedVector2Array([Vector2(5, 17), Vector2(5, 8), Vector2(9, 12), Vector2(12, 6),
					Vector2(15, 12), Vector2(19, 8), Vector2(19, 17)]), Color("#B8860B"))
			"coin":
				draw_circle(c, 7.0, Color("#B8860B"))
				draw_arc(c, 5.0, 0.0, TAU, 16, INK, 1.0)
			"fire":
				draw_colored_polygon(PackedVector2Array([Vector2(12, 4), Vector2(18, 14), Vector2(15, 20), Vector2(9, 20),
					Vector2(6, 14)]), INK_RED)
				draw_colored_polygon(PackedVector2Array([Vector2(12, 11), Vector2(15, 17), Vector2(9, 17)]), Color("#E0A030"))
			"skull":
				draw_circle(Vector2(12, 11), 6.0, INK)
				draw_rect(Rect2(9, 15, 6, 4), INK)
				draw_circle(Vector2(10, 11), 1.6, PARCHMENT)
				draw_circle(Vector2(14, 11), 1.6, PARCHMENT)
			"broken":
				draw_line(Vector2(5, 12), Vector2(11, 12), INK, 3.0)
				draw_line(Vector2(13, 10), Vector2(19, 14), INK, 3.0)
			_:
				draw_colored_polygon(PackedVector2Array([Vector2(8, 4), Vector2(18, 7), Vector2(8, 11)]), INK_RED)
				draw_line(Vector2(8, 4), Vector2(8, 20), INK, 2.0)


## Vignette motif for a moment kind.
static func motif(kind: String) -> String:
	match kind:
		"first_blood", "siege_broken", "relief":
			return "swords"
		"town_captured", "lord_falls", "comeback", "last_town":
			return "tower"
		"wonder_built", "wonder_taken", "title_claimed", "title_stolen", "match_end":
			return "crown"
		"caravan_lost":
			return "coin"
		"revolt", "crisis":
			return "fire"
		"hero_fell":
			return "skull"
		"betrayal", "joint_broken":
			return "broken"
	return "banner"


func _ready() -> void:
	if _list != null:
		return
	name = "ChronicleScroll"
	custom_minimum_size = Vector2(520, 330)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(sc)
	_list = VBoxContainer.new()
	_list.name = "Moments"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	sc.add_child(_list)


func _draw() -> void:
	var r := Rect2(Vector2(14, 10), size - Vector2(28, 20))
	draw_rect(r, PARCHMENT)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 6)), PARCHMENT_DARK)
	draw_rect(Rect2(Vector2(r.position.x, r.end.y - 6), Vector2(r.size.x, 6)), PARCHMENT_DARK)
	draw_rect(r, PARCHMENT_DARK, false, 2.0)
	for y: float in [r.position.y, r.end.y]:
		draw_rect(Rect2(Vector2(6, y - 5), Vector2(size.x - 12, 10)), ROD)
		draw_circle(Vector2(6, y), 6.0, ROD)
		draw_circle(Vector2(size.x - 6, y), 6.0, ROD)
	var seal := Vector2(r.end.x - 26, r.end.y - 22)
	draw_circle(seal, 13.0, INK_RED)
	draw_arc(seal, 9.0, 0.0, TAU, 20, Color(1, 0.8, 0.7, 0.5), 1.5)


func _label(text: String, px: int, color: Color, heading: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	if heading:
		l.add_theme_font_override("font", UiTheme.font(true))
	return l


## Fills the scroll from `ch` (top moments, heroes) and the realm's `fate`.
func show_chronicle(ch: Chronicle, fate: String) -> void:
	if _list == null:
		_ready()
	for c: Node in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var head := _label("The Chronicle of Lumbria", 18, INK, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list.add_child(head)
	_fate = _label(fate, 12, INK_RED)
	_fate.name = "Fate"
	_fate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list.add_child(_fate)
	var moments: Array[Dictionary] = ch.top()
	if moments.is_empty():
		_list.add_child(_label("A quiet reign: no deeds worth the ink.", 12, INK))
	for e: Dictionary in moments:
		var row := HBoxContainer.new()
		row.name = "Moment%d" % int(e["id"])
		row.add_theme_constant_override("separation", 6)
		row.add_child(Vignette.new(String(e["kind"])))
		row.add_child(_label("[%s] %s" % [Game.format_clock(float(e["t"])), String(e["text"])], 12, INK))
		_list.add_child(row)
	var hs: Array[Dictionary] = ch.hero_list()
	if not hs.is_empty():
		_list.add_child(_label("Heroes of the realm", 14, INK, true))
		for h: Dictionary in hs:
			var line: String = "%s, %s%s" % [String(h["full"]), String(h["deed"]),
				"" if bool(h["alive"]) else " (fallen)"]
			var row := HBoxContainer.new()
			row.add_child(Vignette.new("hero_fell" if not bool(h["alive"]) else "hero"))
			row.add_child(_label(line, 12, INK))
			_list.add_child(row)
	queue_redraw()


## Number of moment rows shown (tests).
func moment_rows() -> int:
	var n: int = 0
	for c: Node in _list.get_children():
		if String(c.name).begins_with("Moment"):
			n += 1
	return n
