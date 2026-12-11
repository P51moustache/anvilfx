@tool
extends PanelContainer
## One effect in the dock's grid: the effect playing on its pack's floor with its star and loop tag over it, then its
## name, size and length. Click it to preview it; double-click it to add it under the selected node, or drag it into
## the 2D view to add it where it lands. Adding never opens the effect's own scene (effect_drag.gd says why).
## From the keyboard: a card that takes focus is chosen, the arrows ask the grid for the next card, Enter adds it and
## Space replays the preview. The focused card wears the theme's focus ring (dock_theme.gd). A trial card (a paid
## pack the project lacks, trials.gd) wears a "try" tag with the price and plays without the trial mark, which the
## preview and the scene show.

signal chosen(entry: Dictionary)
signal add_requested(entry: Dictionary)
signal favourite_toggled(id: String)
signal move_requested(direction: Vector2i)   # an arrow key: the grid finds the card that way
signal replay_requested

const Library = preload("library.gd")
const Trials = preload("trials.gd")
const Stage = preload("stage.gd")
const Look = preload("look.gd")
const Effect = preload("../effect.gd")
const EffectDrag = preload("effect_drag.gd")
const STAGE_SIZE = Vector2(150, 88)
const ARROWS = {KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN}
const ADD_KEYS = [KEY_ENTER, KEY_KP_ENTER]
const LOCK_ICON = "<svg xmlns='http://www.w3.org/2000/svg' width='10' height='10' fill='none' stroke='#f1efea' stroke-width='1.2' stroke-linecap='round'><rect x='1.8' y='4.6' width='6.4' height='4.6' rx='1'/><path d='M3.3 4.6V3.2a1.7 1.7 0 0 1 3.4 0v1.4'/></svg>"
const LOCK_SIZE = 10
const TRIAL_TIP = "\nTrial of a paid pack (%s): a low-resolution copy to try in your scene, with a small watermark. Buy the pack for the full effects."

var entry: Dictionary = {}
var selected: bool = false:
	set(value):
		selected = value
		_restyle()

var _stage := Stage.new()
var _star := Button.new()
var _favourite := false


func setup(p_entry: Dictionary) -> void:
	entry = p_entry
	tooltip_text = "%s\n%s · %s\nClick to preview. Double-click or Enter to add it to the selected node, or drag it into the 2D view.\nArrows move between effects, Space replays." % [
		entry["title"], entry["pack"], entry["category"]]
	if Trials.is_trial(entry):
		tooltip_text += TRIAL_TIP % Trials.of(entry).get("price", "")
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	theme_type_variation = Look.CARD
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(queue_redraw)
	mouse_filter = Control.MOUSE_FILTER_PASS   # a zip dropped on a card reaches the dock, which installs it


func _ready() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(Look.px(self, 2)))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_build_stage())
	var title := Label.new()
	title.text = entry["title"]
	title.clip_text = true
	box.add_child(_padded(title))
	box.add_child(_padded(Look.small(Library.size_line(entry))))
	add_child(box)
	_restyle()
	var effect := _stage.show_effect(entry["json"])
	effect.repeat = Effect.Repeat.LOOP   # replay with no gap, so a card is never an empty floor
	effect.show_trial_mark = false   # the "try" tag says it; words this small would only be noise


## Stop drawing while filtered out of the grid (hidden viewports skip rendering, the effect stops ticking).
func set_shown(shown: bool) -> void:
	visible = shown
	if _stage.effect:
		_stage.effect.process_mode = Node.PROCESS_MODE_INHERIT if shown else Node.PROCESS_MODE_DISABLED


## Play the effect in the game's palette, or as made (the dock's before and after view).
func set_recoloured(on: bool) -> void:
	_stage.recoloured = on


func set_favourite(favourite: bool) -> void:
	_favourite = favourite
	_show_star()


func _build_stage() -> Control:
	var holder := MarginContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.custom_minimum_size = Vector2(Look.px(self, STAGE_SIZE.x), Look.px(self, STAGE_SIZE.y))
	_stage.floor_color = Look.pack_floor(entry["ground"])
	_stage.show_grid = false
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_stage)
	var over := HBoxContainer.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if entry["loops"]:
		var tag := Look.tag(self, "loop")
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		over.add_child(tag)
	if Trials.is_trial(entry):
		var trial := Look.tag(self, ("try  ·  " + String(Trials.of(entry).get("price", ""))).trim_suffix("  ·  "),
				Look.svg_icon(LOCK_ICON, LOCK_SIZE, Look.px(self, LOCK_SIZE)))
		trial.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		over.add_child(trial)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(gap)
	_star.theme_type_variation = Look.FLAT
	_star.focus_mode = Control.FOCUS_NONE
	_star.pressed.connect(func() -> void: favourite_toggled.emit(entry["id"]))
	_show_star()
	over.add_child(_star)
	holder.add_child(Look.margin(self, over, 2))
	return holder


func _show_star() -> void:
	_star.icon = Look.icon(self, "Favorites" if _favourite else "NonFavorite")
	_star.tooltip_text = "Remove from Favourites" if _favourite else "Add to Favourites"


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			add_requested.emit(entry)
		else:
			chosen.emit(entry)
		accept_event()
	elif event is InputEventKey and event.pressed and not _has_modifier(event):
		_key(event)


## Arrows repeat while held; Enter and Space act once per press. Anything else goes on to the dock and the editor.
func _key(event: InputEventKey) -> void:
	if ARROWS.has(event.keycode):
		move_requested.emit(ARROWS[event.keycode])
	elif event.echo:
		return
	elif event.keycode in ADD_KEYS:
		add_requested.emit(entry)
	elif event.keycode == KEY_SPACE:
		replay_requested.emit()
	else:
		return
	accept_event()


## Shortcuts (Ctrl+F, the editor's own) are never taken by a card.
static func _has_modifier(event: InputEventKey) -> bool:
	return event.ctrl_pressed or event.meta_pressed or event.alt_pressed or event.shift_pressed


## Focus from the keyboard chooses the card, so the preview always shows what Enter would add. A click chooses it
## itself in _gui_input, which runs after focus is taken: choosing here too would restart the preview twice.
func _on_focus_entered() -> void:
	queue_redraw()
	if not selected and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		chosen.emit(entry)


func _draw() -> void:
	if has_focus():
		draw_style_box(get_theme_stylebox("focus", Look.CARD), Rect2(Vector2.ZERO, size))


func _get_drag_data(_at: Vector2) -> Variant:
	var label := Label.new()
	label.text = entry["title"]
	set_drag_preview(label)
	return EffectDrag.data(entry)


func _padded(control: Control) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, int(Look.px(self, 7)))
	margin.add_child(control)
	return margin


func _restyle() -> void:
	if is_inside_tree():
		add_theme_stylebox_override("panel", Look.card_style(self, selected))
