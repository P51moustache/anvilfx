@tool
extends ScrollContainer
## The cards. They are made once per library scan and shown or hidden by the filter, so their previews keep playing
## while the person searches. The arrow keys move focus across the shown cards as they are laid out.

signal chosen(entry: Dictionary)
signal add_requested(entry: Dictionary)
signal favourite_toggled(id: String)
signal replay_requested
signal left_top   # Up from the top row: the search field above takes over

const Card = preload("effect_card.gd")
const Look = preload("look.gd")
const DockTheme = preload("dock_theme.gd")
const CARD_GAP = 8
const CARD_PADDING = 6   # a card's edge around its stage
const GUTTER = 10        # kept free for the scroll bar

var _room := MarginContainer.new()   # keeps the focus ring of an edge card inside the scroll area
var _flow := GridContainer.new()
var _cards := {}          # key(entry) -> Card
var _selected := ""
var _recoloured := true


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER   # disabled would make the columns the panel's minimum
	mouse_filter = Control.MOUSE_FILTER_PASS
	follow_focus = true
	_room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room.mouse_filter = Control.MOUSE_FILTER_PASS
	_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room.add_child(_flow)
	add_child(_room)
	resized.connect(_fit_columns)


func _ready() -> void:
	for side in ["left", "top", "right", "bottom"]:
		_room.add_theme_constant_override("margin_" + side, int(Look.px(self, DockTheme.focus_ring_reach())))
	_flow.add_theme_constant_override("h_separation", int(Look.px(self, CARD_GAP)))
	_flow.add_theme_constant_override("v_separation", int(Look.px(self, CARD_GAP)))
	_fit_columns()


## As many columns as fit at the cards' smallest width, sharing the room between them.
func _fit_columns() -> void:
	if not is_inside_tree():
		return
	var gap := Look.px(self, CARD_GAP)
	var card := Look.px(self, Card.STAGE_SIZE.x + CARD_PADDING)
	var room := size.x - Look.px(self, GUTTER + 2 * DockTheme.focus_ring_reach())
	_flow.columns = maxi(1, int((room + gap) / (card + gap)))


## Where an arrow press leads from card `index` of `count` shown, laid out `columns` wide: Left and Right run on
## across rows, Down from the row above a shorter last row lands on its last card, and Up from the top row gives -1.
@warning_ignore("integer_division")
static func step(index: int, count: int, columns: int, direction: Vector2i) -> int:
	if direction.x != 0:
		return clampi(index + direction.x, 0, count - 1)
	var to := index + direction.y * columns
	if to < 0:
		return -1
	if to >= count:
		var last_row := (count - 1) / columns
		return count - 1 if index / columns < last_row else index
	return to


## Put focus on the chosen card if it is shown, else on the first shown one. False when no card is shown.
func focus_selected() -> bool:
	var shown := _shown()
	if shown.is_empty():
		return false
	var card = _cards.get(_selected)
	(card if card in shown else shown[0]).grab_focus()
	return true


func _shown() -> Array:
	return _flow.get_children().filter(func(card: Control) -> bool: return card.visible and not card.is_queued_for_deletion())


func _move(card: Control, direction: Vector2i) -> void:
	var shown := _shown()
	var to := step(shown.find(card), shown.size(), _flow.columns, direction)
	if to < 0:
		left_top.emit()
	else:
		shown[to].grab_focus()


static func key(entry: Dictionary) -> String:
	return "%s|%s" % [entry["json"], entry["pack"]]


## Make a card for every entry (after a scan), dropping the old ones.
func set_entries(entries: Array) -> void:
	for card in _cards.values():
		card.queue_free()
	_cards.clear()
	for entry in entries:
		var card := Card.new()
		card.setup(entry)
		card.set_recoloured(_recoloured)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.chosen.connect(func(e: Dictionary) -> void: chosen.emit(e))
		card.add_requested.connect(func(e: Dictionary) -> void: add_requested.emit(e))
		card.favourite_toggled.connect(func(id: String) -> void: favourite_toggled.emit(id))
		card.move_requested.connect(func(direction: Vector2i) -> void: _move(card, direction))
		card.replay_requested.connect(func() -> void: replay_requested.emit())
		_flow.add_child(card)
		_cards[key(entry)] = card
	select(_selected)


## Show only `entries`, in the library's order.
func show_only(entries: Array) -> void:
	var keep := {}
	for entry in entries:
		keep[key(entry)] = true
	for k in _cards:
		_cards[k].set_shown(keep.has(k))


func select(entry_key: String) -> void:
	_selected = entry_key
	for k in _cards:
		_cards[k].selected = k == entry_key


## Every card in the game's palette, or as made (the before and after view).
func set_recoloured(on: bool) -> void:
	_recoloured = on
	for card in _cards.values():
		card.set_recoloured(on)


## Which cards wear a filled star. ids: the favourite effects' ids.
func show_favourites(ids: Array) -> void:
	for card in _cards.values():
		card.set_favourite(card.entry["id"] in ids)
