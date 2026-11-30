extends CanvasLayer
## `AudioUnlock` autoload (issue #226): browsers start the Web Audio context
## suspended until the player clicks, taps or presses a key. On the web build
## this shows a small "Click to enable sound" prompt on every screen (title
## and in-match), resumes the audio context on the first gesture through the
## `window.lumbriaResumeAudio()` helper that the Web export injects into
## index.html (`html/head_include`), and hides the prompt once the context
## reports "running". Native builds never show it: their audio is already
## live, so `unlocked` starts true.

const PROMPT_TEXT := "Click to enable sound"
const POLL_SECONDS := 0.25
const RESUME_JS := "window.lumbriaResumeAudio ? window.lumbriaResumeAudio() : 'none'"
const STATE_JS := "window.lumbriaAudioState ? window.lumbriaAudioState() : 'none'"

signal audio_unlocked

var is_web: bool = false
var unlocked: bool = true
var prompt: PanelContainer
var label: Label
## Times the resume helper was called, for tests.
var resume_calls: int = 0
## Last AudioContext state the page reported ("running", "suspended", or
## "none" when no context / helper exists).
var last_state: String = ""
## Runs a JavaScript expression and returns its result. Tests swap it for a
## fake so CI never needs a browser.
var js_eval: Callable
var _poll: float = 0.0


func _init() -> void:
	js_eval = _eval_js


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_prompt()
	configure(OS.has_feature("web"))


## Web builds start locked with the prompt shown; native builds start
## unlocked with no prompt.
func configure(web: bool) -> void:
	is_web = web
	unlocked = not web
	last_state = ""
	_poll = 0.0
	prompt.visible = web
	set_process(web)
	set_process_input(web)


func is_prompt_visible() -> bool:
	return prompt != null and prompt.visible


func _input(event: InputEvent) -> void:
	if not unlocked and is_unlock_gesture(event):
		unlock()


## A press that counts as a user gesture for the browser's autoplay policy.
static func is_unlock_gesture(event: InputEvent) -> bool:
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		return event.is_pressed()
	if event is InputEventKey:
		return event.is_pressed() and not event.is_echo()
	return false


## Asks the page to resume every suspended AudioContext. The input event is
## not consumed, so the click still reaches the button under it.
func unlock() -> void:
	if unlocked:
		return
	resume_calls += 1
	_apply_state(String(js_eval.call(RESUME_JS)))


func _process(delta: float) -> void:
	if unlocked:
		set_process(false)
		return
	_poll += delta
	if _poll < POLL_SECONDS:
		return
	_poll = 0.0
	# The page's own capture listener may have resumed the context already.
	var state: String = String(js_eval.call(STATE_JS))
	if state == "running":
		_apply_state(state)
	else:
		last_state = state


## "running" unlocks. "none" means no context or helper exists, so there is
## nothing left to wait for (the engine resumes on input itself) and the
## prompt hides once the player has clicked.
func _apply_state(state: String) -> void:
	last_state = state
	if state != "running" and not (state == "none" and resume_calls > 0):
		return
	unlocked = true
	prompt.visible = false
	Settings.apply()
	Sfx.confirm()
	audio_unlocked.emit()


func _eval_js(code: String) -> Variant:
	if not OS.has_feature("web"):
		return "none"
	var result: Variant = JavaScriptBridge.eval(code, true)
	return "none" if result == null else result


func _build_prompt() -> void:
	prompt = PanelContainer.new()
	prompt.name = "SoundPrompt"
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.08, 0.07, 0.05, 0.88)
	box.border_color = Color(0.85, 0.68, 0.32)
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	prompt.add_theme_stylebox_override("panel", box)
	label = Label.new()
	label.text = PROMPT_TEXT
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.7))
	prompt.add_child(label)
	add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
