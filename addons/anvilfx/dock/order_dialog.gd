@tool
extends ConfirmationDialog
## "Order a custom effect": the developer describes the effect, picks their game's view and the effect's size, and can
## add a screenshot of their game (a file, or the scene view as it is now). Continue sends the order on
## (order_requested); the dock opens the private order form with it filled in (custom_order.gd has the rules).

signal order_requested(order: Dictionary)

const CustomOrder = preload("custom_order.gd")
const Look = preload("look.gd")
const MIN_WIDTH = 560
const BRIEF_HEIGHT = 110
const THUMB_SIZE = Vector2(200, 112)
const SEPARATION = 8
const DIALOG_PADDING = 16   # both sides of the dialog's frame; the wrapped notes get the rest of MIN_WIDTH
const BRIEF_HINT = "What it is, its colours and how it moves. For example: a green poison cloud that puffs up, lingers and fades, for a slime boss's attack."

## Returns an OS path to a fresh picture of the editor's scene view, or "" (set by the plugin; none outside the editor).
var capture_view: Callable = Callable()

var _brief := TextEdit.new()
var _view := OptionButton.new()
var _size := OptionButton.new()
var _shot_path := LineEdit.new()
var _thumb := TextureRect.new()
var _grab := Button.new()
var _clear := Button.new()
var _note := Label.new()
var _price := Label.new()
var _picker: EditorFileDialog
var _body := VBoxContainer.new()
var _screenshot := ""


func _init() -> void:
	title = "Order a custom effect"
	ok_button_text = "Continue to order (%s)" % CustomOrder.PRICE
	_body.add_child(_form())
	_price.text = "%s for one effect, made for your game and delivered %s as a pack zip: Install pack puts it in this tab." % [
			CustomOrder.PRICE, CustomOrder.DELIVERY]
	_price.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_price)
	_note.modulate = Look.MUTED
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_note)
	add_child(_body)
	_brief.text_changed.connect(_refresh)
	confirmed.connect(func() -> void: order_requested.emit(order()))
	_refresh()


## Show the dialog, keeping what was typed last time.
func open() -> void:
	_fit_display_scale()
	_grab.visible = capture_view.is_valid()
	popup_centered()
	_brief.grab_focus()
	_shrink_to_content.call_deferred()


## The form's answers as custom_order.gd reads them.
func order() -> Dictionary:
	return {
		"brief": _brief.text,
		"view": CustomOrder.VIEWS[_view.selected][1],
		"px": CustomOrder.SIZES[_size.selected],
		"screenshot": _screenshot,
	}


## Fill the form (the tests use it; a dialog opened again keeps its answers).
func fill(brief: String, view: String = "", px: int = 0) -> void:
	_brief.text = brief
	for i in CustomOrder.VIEWS.size():
		if CustomOrder.VIEWS[i][1] == view:
			_view.select(i)
	if CustomOrder.SIZES.has(px):
		_size.select(CustomOrder.SIZES.find(px))
	_refresh()


## Attach the picture at `path` (an OS path); "" removes it.
func use_screenshot(path: String) -> void:
	var image := Image.load_from_file(path) if path != "" else null
	if path != "" and (image == null or image.is_empty()):
		_note.text = "Could not read %s as an image." % path.get_file()
		return
	_screenshot = path
	_shot_path.text = path.get_file()
	_thumb.texture = ImageTexture.create_from_image(image) if image else null
	_thumb.visible = image != null
	_clear.visible = image != null
	_refresh()


## Wrapped labels measure their height at the width they had before the first layout, which leaves the dialog far too
## tall (its buttons below the screen); once laid out at full width, size it to its content again.
func _shrink_to_content() -> void:
	size = Vector2i(size.x, 0)
	move_to_center()


func _fit_display_scale() -> void:
	var text_width := Look.px(_body, MIN_WIDTH - DIALOG_PADDING)
	_price.custom_minimum_size.x = text_width
	_note.custom_minimum_size.x = text_width
	min_size = Vector2i(int(Look.px(_body, MIN_WIDTH)), 0)
	_brief.custom_minimum_size.y = Look.px(_body, BRIEF_HEIGHT)
	_thumb.custom_minimum_size = THUMB_SIZE * Look.display_scale(_body)
	_body.add_theme_constant_override("separation", int(Look.px(_body, SEPARATION)))


func _form() -> GridContainer:
	var form := GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", Look.FORM_H_GAP)
	form.add_theme_constant_override("v_separation", Look.FORM_V_GAP)
	_brief.placeholder_text = BRIEF_HINT
	_brief.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_brief.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(form, "The effect", _brief, "Say it as you would to an artist: what, colours, motion, when it plays in your game")
	for view in CustomOrder.VIEWS:
		_view.add_item(view[0])
	_row(form, "Your game's view", _view, "The camera your game uses; the effect is drawn for it")
	for px in CustomOrder.SIZES:
		_size.add_item("%d px" % px)
	_size.select(CustomOrder.SIZES.find(CustomOrder.DEFAULT_SIZE))
	_row(form, "Size in game", _size, "How wide the effect is drawn on screen in your game")
	_row(form, "Screenshot", _shot_line(), "Optional: a picture of your game, so the effect matches its look and scale")
	form.add_child(Control.new())
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	_thumb.visible = false
	form.add_child(_thumb)
	return form


func _shot_line() -> HBoxContainer:
	var line := HBoxContainer.new()
	_shot_path.editable = false
	_shot_path.placeholder_text = "Optional"
	_shot_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_shot_path)
	var choose := Button.new()
	choose.text = "Choose..."
	choose.tooltip_text = "Pick a screenshot of your game"
	choose.pressed.connect(_choose_file)
	line.add_child(choose)
	_grab.text = "Use scene view"
	_grab.tooltip_text = "Attach a picture of the editor's scene view as it is now"
	_grab.pressed.connect(func() -> void: use_screenshot(str(capture_view.call())))
	line.add_child(_grab)
	_clear.text = "Remove"
	_clear.visible = false
	_clear.pressed.connect(func() -> void: use_screenshot(""))
	line.add_child(_clear)
	return line


func _row(form: GridContainer, label: String, field: Control, tip: String) -> void:
	var name_label := Label.new()
	name_label.text = label
	name_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	form.add_child(name_label)
	field.tooltip_text = tip
	form.add_child(field)


func _choose_file() -> void:
	if _picker == null:
		_picker = EditorFileDialog.new()
		_picker.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_picker.access = EditorFileDialog.ACCESS_FILESYSTEM
		_picker.title = "Choose a screenshot of your game"
		_picker.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Images")
		_picker.file_selected.connect(use_screenshot)
		add_child(_picker)
	_picker.popup_file_dialog()


func _refresh() -> void:
	var problem := CustomOrder.problem(order())
	get_ok_button().disabled = problem != ""
	if problem != "":
		_note.text = problem
	elif _screenshot != "":
		_note.text = "Next: the order form opens in your browser with this filled in. Drop the screenshot there; its file is shown for you."
	else:
		_note.text = "Next: the order form opens in your browser with this filled in, ready to pay."
