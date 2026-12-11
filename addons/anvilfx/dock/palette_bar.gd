@tool
extends PanelContainer
## The strip above the cards that matches every effect to the person's game. With no palette yet it invites a
## screenshot: dropped on the dock or chosen here. With one it shows the game's main colours as swatches, a Strength
## slider, a Before switch that shows the effects as made for comparison, and buttons to pick another screenshot or
## clear the palette. It only reports what the person does; the dock keeps the palette (game_palette.gd).

signal choose_pressed
signal strength_changed(value: float)   # while the slider moves: show it, don't save yet
signal strength_settled(value: float)   # the slider let go: keep it
signal before_toggled(on: bool)
signal clear_pressed

const Look = preload("look.gd")
const SWATCH_SIZE = 14
const SWATCH_RADIUS = 3
const SLIDER_MIN_WIDTH = 60
const PERCENT_WIDTH = 34
const GAP = 6
const INVITE = "Match your game: drop a screenshot here"
const INVITE_TIP = "Drop a screenshot of your game on the AnvilFX tab (from the FileSystem or your desktop), or choose one. The effects take on its colours, in every card, the preview and your game."

var _invite := HBoxContainer.new()
var _matched := HBoxContainer.new()
var _swatches := HBoxContainer.new()
var _strength := HSlider.new()
var _percent := Label.new()
var _before := Button.new()
var _colours := PackedColorArray()
var _level := 0.0


func _ready() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Look.PANEL
	box.set_corner_radius_all(int(Look.px(self, Look.RADIUS)))
	box.set_border_width_all(1)
	box.border_color = Look.LINE
	box.content_margin_left = Look.px(self, 8)
	box.content_margin_right = Look.px(self, 4)
	box.content_margin_top = Look.px(self, 3)
	box.content_margin_bottom = Look.px(self, 3)
	add_theme_stylebox_override("panel", box)
	tooltip_text = INVITE_TIP
	var line := HBoxContainer.new()
	line.add_child(_build_invite())
	line.add_child(_build_matched())
	add_child(line)
	_show()


## Show `colours` (none: the invitation) at `strength` 0..1. May be called before the strip is in the tree.
func show_palette(colours: PackedColorArray, strength: float) -> void:
	_colours = colours
	_level = strength
	if is_node_ready():
		_show()


func _show() -> void:
	var colours := _colours
	var strength := _level
	_invite.visible = colours.is_empty()
	_matched.visible = not colours.is_empty()
	for child in _swatches.get_children():
		child.queue_free()
	for colour in colours:
		_swatches.add_child(_swatch(colour))
	_strength.set_value_no_signal(strength)
	_show_percent(strength)
	if colours.is_empty() and _before.button_pressed:
		_before.button_pressed = false   # nothing to compare with: back to the normal view


## Whether the Before switch shows the effects as made.
func before() -> bool:
	return _before.button_pressed


func _build_invite() -> Control:
	_invite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_invite.add_theme_constant_override("separation", int(Look.px(self, GAP)))
	var words := Look.small(INVITE)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.clip_text = true
	words.mouse_filter = Control.MOUSE_FILTER_PASS   # its tooltip is the strip's
	_invite.add_child(words)
	_invite.add_child(_button("Choose...", "Load", "Pick a screenshot of your game", choose_pressed.emit))
	return _invite


func _build_matched() -> Control:
	_matched.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_matched.add_theme_constant_override("separation", int(Look.px(self, GAP)))
	_swatches.add_theme_constant_override("separation", int(Look.px(self, 2)))
	_swatches.tooltip_text = "Your game's main colours"
	_swatches.mouse_filter = Control.MOUSE_FILTER_PASS
	_matched.add_child(_swatches)
	_strength.min_value = 0.0
	_strength.max_value = 1.0
	_strength.step = 0.05
	_strength.focus_mode = Control.FOCUS_NONE
	_strength.custom_minimum_size.x = Look.px(self, SLIDER_MIN_WIDTH)
	_strength.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strength.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_strength.tooltip_text = "How strongly the effects take your game's colours"
	_strength.value_changed.connect(func(value: float) -> void:
		_show_percent(value)
		strength_changed.emit(value))
	_strength.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			strength_settled.emit(_strength.value))
	_matched.add_child(_strength)
	_percent.theme_type_variation = Look.SMALL
	_percent.modulate = Look.MUTED
	_percent.custom_minimum_size.x = Look.px(self, PERCENT_WIDTH)
	_matched.add_child(_percent)
	_before.text = "Before"
	_before.toggle_mode = true
	_before.theme_type_variation = Look.FLAT
	_before.focus_mode = Control.FOCUS_NONE
	_before.tooltip_text = "Show the effects as made, to compare with your game's colours"
	_before.toggled.connect(func(on: bool) -> void: before_toggled.emit(on))
	_matched.add_child(_before)
	_matched.add_child(_button("", "Load", "Match another screenshot", choose_pressed.emit))
	_matched.add_child(_button("", "Close", "Clear: play the effects in their own colours", clear_pressed.emit))
	return _matched


func _button(text: String, icon_name: String, tip: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.icon = Look.icon(self, icon_name)
	button.theme_type_variation = Look.FLAT
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = tip
	button.pressed.connect(action)
	return button


func _swatch(colour: Color) -> Panel:
	var swatch := Panel.new()
	swatch.custom_minimum_size = Vector2.ONE * Look.px(self, SWATCH_SIZE)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(int(Look.px(self, SWATCH_RADIUS)))
	box.set_border_width_all(1)
	box.border_color = Look.LINE
	swatch.add_theme_stylebox_override("panel", box)
	return swatch


func _show_percent(strength: float) -> void:
	_percent.text = "%d%%" % roundi(strength * 100.0)
