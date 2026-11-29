extends ScreenPanel
## Credits (C3).

const LINES: Array = [
	["Game", "Lumbria: Crowns & Roads, by Superpantman92 and contributors."],
	["Engine", "Godot Engine 4.7 (MIT licence), godotengine.org."],
	["Fonts", "Cinzel by Natanael Gama / The Cinzel Project Authors and Inter by Rasmus Andersson / The Inter Project Authors, both under the SIL Open Font License 1.1 (assets/fonts/*-OFL.txt)."],
	["Tests", "GUT 9.7.1 (MIT licence)."],
	["Art", "Placeholder low-poly models from Godot primitives; Town Hall model by the owner. Flat SVG icons and procedural UI sounds made for this project."],
	["Code", "Built with Claude Code and Codex agents."],
]


func _init() -> void:
	super("Credits", Vector2(600, 420))
	name = "CreditsPanel"
	for l: Array in LINES:
		add_heading(String(l[0]))
		add_text(String(l[1]))
