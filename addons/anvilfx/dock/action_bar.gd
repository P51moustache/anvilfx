@tool
extends HBoxContainer
## The line under the browser: the node the effect will go under, Add to selected node and Copy code. The dock decides
## what those do; this only shows them. For a trial effect (a paid pack's watermarked copy, trials.gd) Add reads
## "Try in scene", Copy code is off (spawn() can't find a trial) and a Buy button leads. Their width never changes as the Add button's label grows or says "Copied".

signal add_pressed
signal copy_pressed
signal buy_pressed

const Look = preload("look.gd")
const Speed = preload("speed.gd")
const COPIED_SECONDS = 1.5       # how long the Copy code button says "Copied"
const WIDEST_ADD = "Add to selected node  ·  1.5×"
const BUTTON_HEIGHT = 30
const COPY_TIP = "Copy the line that spawns this effect from your game code (AnvilFX.spawn)"
const COPY_TIP_3D = "Copy the line that spawns this effect in your 3D game (AnvilFX.spawn3d)"
const COPY_TIP_TRIAL = "Buy the pack to spawn its effects from code: trial copies are for trying in the editor"
const ADD_WORDS = "Add to selected node"
const TRY_WORDS = "Try in scene"
const ADD_TIP = "Add this effect's scene as a child of the node selected in the Scene tree (Ctrl+Z undoes it)"
const TRY_TIP = "Add this low-resolution trial copy under the selected node to see it in your own scene. It wears a small \"AnvilFX trial\" mark and stays out of exported games until you buy the pack (Ctrl+Z undoes it)"
const BUY_TIP = "Open this pack's store page in your browser. Install the zip you get and the full-resolution effects replace the trial"

var _target := Label.new()
var _add := Button.new()
var _copy := Button.new()
var _buy := Button.new()
var _target_words := ""    # the whole line; only the node's name shows when the words don't fit
var _target_short := ""
var _ready_to_add := false
var _blocked := false
var _three_d := false
var _trial := false


func _ready() -> void:
	_target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target.clip_text = true
	_target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_target.modulate = Look.MUTED
	_target.resized.connect(_fit_target)
	add_child(_target)
	_buy.theme_type_variation = Look.PRIMARY
	_buy.tooltip_text = BUY_TIP
	_buy.focus_mode = Control.FOCUS_NONE
	_buy.visible = false
	_buy.pressed.connect(func() -> void: buy_pressed.emit())
	add_child(_buy)
	_buy.custom_minimum_size.y = Look.px(self, BUTTON_HEIGHT)
	_add.text = ADD_WORDS
	_add.theme_type_variation = Look.PRIMARY
	_add.tooltip_text = ADD_TIP
	_add.focus_mode = Control.FOCUS_NONE
	_add.clip_text = true
	_add.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_add.pressed.connect(func() -> void: add_pressed.emit())
	add_child(_add)
	_add.custom_minimum_size = Vector2(Look.text_width(_add, WIDEST_ADD) + Look.px(self, 32), Look.px(self, BUTTON_HEIGHT))
	_copy.text = "Copy code"
	_copy.tooltip_text = COPY_TIP
	_copy.focus_mode = Control.FOCUS_NONE
	_copy.pressed.connect(func() -> void: copy_pressed.emit())
	add_child(_copy)
	_copy.custom_minimum_size = Vector2(_copy.get_combined_minimum_size().x, Look.px(self, BUTTON_HEIGHT))
	_refresh()


## What "Add to selected node" adds to: a node name, or why it can't (no scene open). `three_d`: a 3D node, which
## gets the effect as a 3D billboard.
func set_target(node_name: String, blocked_reason: String = "", three_d: bool = false) -> void:
	_blocked = blocked_reason != ""
	_target_words = blocked_reason if _blocked else "Selected node:  " + node_name + ("  (3D billboard)" if three_d else "")
	_three_d = three_d
	_target_short = blocked_reason if _blocked else node_name
	_target.tooltip_text = _target_words
	_fit_target()
	_refresh()


## Whether there is an effect to add or copy, and what the Add button says about it. `buy`: the Buy button's words
## for a trial effect, "" for one the project owns.
func show_state(has_effect: bool, speed: float, split: bool, buy: String = "") -> void:
	_ready_to_add = has_effect
	_trial = buy != ""
	_buy.text = buy
	_buy.visible = _trial
	_add.theme_type_variation = &"" if _trial else Look.PRIMARY   # the outlined button: Buy leads
	_add.tooltip_text = TRY_TIP if _trial else ADD_TIP
	var label := TRY_WORDS if _trial else ADD_WORDS
	if not is_equal_approx(speed, 1.0):
		label += "  ·  " + Speed.label(speed)
	if split:
		label += "  ·  split"
	_add.text = label
	_refresh()


## The copy happened: say so for a moment.
func flash_copied() -> void:
	_copy.text = "Copied"
	get_tree().create_timer(COPIED_SECONDS, true, false, true).timeout.connect(func() -> void:
		if is_instance_valid(_copy):
			_copy.text = "Copy code")


func _fit_target() -> void:
	_target.text = _target_words if Look.text_width(_target, _target_words) <= _target.size.x else _target_short


func _refresh() -> void:
	_add.disabled = not _ready_to_add or _blocked
	_copy.disabled = not _ready_to_add or _trial
	_copy.tooltip_text = COPY_TIP_TRIAL if _trial else (COPY_TIP_3D if _three_d else COPY_TIP)
