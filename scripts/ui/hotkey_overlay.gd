class_name HotkeyOverlay
extends ScreenPanel
## Issue #170: ? / F1 overlay listing every shortcut, grouped by context
## (Keybinds.groups(): global keys, each selection's grid keys, the battle
## panel, camera and mouse).


func _init() -> void:
	super("Keyboard Shortcuts", Vector2(760, 560))
	name = "HotkeyOverlay"
	for g: Array in Keybinds.groups():
		add_heading(String(g[0]))
		var grid: GridContainer = Keybinds.build_grid(g[1])
		grid.name = String(g[0]).replace(" ", "")
		content.add_child(grid)


func toggle() -> void:
	if visible:
		close()
	else:
		open()
