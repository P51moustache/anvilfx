@tool
extends PanelContainer
## The AnvilFX bottom panel: the wordmark and actions along the top, the chosen effect on a big stage on the left, the
## filters, the game-palette strip, the playing cards and Add button on the right. With no packs yet, one empty stage takes the whole panel. It
## browses; adding to the scene goes through `add_effect` and installing a pack zip through `install_packs` and
## importing a sprite sheet through `import_sheet`, all supplied by the plugin, so the dock never touches the edited
## scene or the project's files itself. A zip dragged from the FileSystem dock onto it installs too. The preview's
## Speed applies to every effect added from the dock (speed()). Paid packs the project lacks show after its own as
## trial cards (trials.gd): they add to the scene watermarked, and Buy opens the pack's store page. Ctrl+F (Cmd+F on macOS) goes to the search field
## while focus or the mouse is in the dock; Down there goes back to the cards. While the game runs from the editor,
## the Live panel (live_panel.gd) takes the browser's place to tune the effects it plays; it opens on a run's first
## spawn, and the top bar's Live button opens it any time.

const Library = preload("library.gd")
const Trials = preload("trials.gd")
const Look = preload("look.gd")
const DockTheme = preload("dock_theme.gd")
const TopBar = preload("top_bar.gd")
const FilterBar = preload("filter_bar.gd")
const Grid = preload("effect_grid.gd")
const Preview = preload("preview_pane.gd")
const PiecesPanel = preload("pieces_panel.gd")
const ActionBar = preload("action_bar.gd")
const EmptyState = preload("empty_state.gd")
const SpawnCode = preload("spawn_code.gd")
const ImportDialog = preload("import_dialog.gd")
const OrderDialog = preload("order_dialog.gd")
const CustomOrder = preload("custom_order.gd")
const Brand = preload("brand.gd")
const LiveSites = preload("live_sites.gd")
const LivePanel = preload("live_panel.gd")
const PaletteBar = preload("palette_bar.gd")
const GamePalette = preload("../game_palette.gd")
const MIN_HEIGHT = 360   # room for the filters, one whole row of cards and the Add button
const PREVIEW_MIN_WIDTH = 300
const BROWSER_MIN_WIDTH = 340
const BROWSER_STRETCH = 1.15   # the browser has more to fit on one line than the stage
const PANE_MARGIN = 8
## Every link the dock opens says it came from the dock, so itch and zlce.io can count those visits apart from the
## README's and the Asset Library page's. Fixed text only: nothing about the person or their project is sent.
const LINK_TAG = "?utm_source=dock&utm_medium=plugin&utm_campaign=anvilfx&utm_content="
const SHOP_URL = "https://thepixelgoblin.itch.io/" + LINK_TAG + "shop"   # more AnvilFX effect packs
const FEEDBACK_URL = "https://zlce.io/feedback" + LINK_TAG + "feedback"   # private feedback: only the AnvilFX team reads it
const BOARD_URL = "https://thepixelgoblin.itch.io/anvilfx/community" + LINK_TAG + "requests"   # public effect requests

## Called with a scene path when the person adds an effect; the plugin's placer does the work.
var add_effect: Callable = func(_scene: String) -> void: pass
## Returns an OS path to a fresh picture of the editor's scene view, for a custom effect order ("" when it can't).
var capture_view: Callable = Callable()
## Called with zip paths (OS or res://) when the person installs packs from the dock.
var install_packs: Callable = func(_zips: PackedStringArray) -> void: pass
## Called with a sheet's image path and the import settings (sheet_import.gd) when the person imports a sheet.
var import_sheet: Callable = func(_source: String, _settings: Dictionary) -> void: pass
## Called after the game palette changes, to keep it in Project Settings (the plugin saves them).
var save_settings: Callable = func() -> void: pass

var _favourites = null    # favourites.gd
var _entries: Array = []
var _filter := ["all", ""]
var _chosen: Dictionary = {}
var _themed := VBoxContainer.new()   # everything but the dialogs, which keep the editor's look
var _top_bar := TopBar.new()
var _main := HBoxContainer.new()
var _empty := EmptyState.new()
var _preview := Preview.new()
var _browser := VBoxContainer.new()
var _filters := FilterBar.new()
var _palette := PaletteBar.new()
var _grid := Grid.new()
var _pieces := PiecesPanel.new()
var _actions := ActionBar.new()
var _live_sites := LiveSites.new()
var _live := LivePanel.new()
var _dialog: EditorFileDialog = null
var _import: ImportDialog = null
var _order: OrderDialog = null
var _screenshot_dialog: EditorFileDialog = null
var _pending_pack := ""   # a pack just installed: shown once the rescan lists it
var _pending_scene := ""  # an effect just imported: chosen once the rescan lists it
var _three_d := false     # the selected node is 3D: Copy code writes spawn3d()


func _init() -> void:
	name = "AnvilFX"
	_preview.use_pieces(_pieces)
	_filters.filter_chosen.connect(_on_filter)
	_filters.query_changed.connect(func(_text: String) -> void: _refilter())
	_grid.chosen.connect(_choose)
	_grid.add_requested.connect(func(entry: Dictionary) -> void: add_effect.call(entry["scene"]))
	_grid.favourite_toggled.connect(_on_favourite)
	_grid.replay_requested.connect(func() -> void: _preview.replay())
	_grid.left_top.connect(_filters.focus_search)
	_filters.browse_requested.connect(func() -> void: _grid.focus_selected())
	_preview.changed.connect(_show_actions)
	_preview.pieces_toggled.connect(_show_pieces)
	_pieces.closed.connect(func() -> void: _preview.close_pieces())
	_live.use_sites(_live_sites)
	_live.closed.connect(func() -> void: _show_live(false))
	_live.site_picked.connect(_show_live_effect)
	_live_sites.first_played.connect(func() -> void: _show_live(true))
	_top_bar.live_pressed.connect(func() -> void: _show_live(true))
	_actions.add_pressed.connect(_add_chosen)
	_actions.copy_pressed.connect(_copy_chosen)
	_actions.buy_pressed.connect(_buy_chosen)
	_top_bar.install_pressed.connect(_browse)
	_empty.install_pressed.connect(_browse)
	_top_bar.import_pressed.connect(_open_import)
	_palette.choose_pressed.connect(_choose_screenshot)
	_palette.strength_changed.connect(func(value: float) -> void: GamePalette.store(GamePalette.colours(), value))
	_palette.strength_settled.connect(func(_value: float) -> void: save_settings.call())
	_palette.before_toggled.connect(_show_before)
	_palette.clear_pressed.connect(func() -> void: _keep_palette(PackedColorArray()))
	_palette.show_palette(GamePalette.colours(), GamePalette.strength())
	_top_bar.shop_pressed.connect(func() -> void: OS.shell_open(SHOP_URL))
	_top_bar.order_pressed.connect(_open_order)
	_top_bar.feedback_pressed.connect(func() -> void: OS.shell_open(FEEDBACK_URL))
	_top_bar.board_pressed.connect(func() -> void: OS.shell_open(BOARD_URL))


## Built here, not in _init: the sizes need the editor's display scale, which a control has only in the tree, and the
## children's _ready run after this.
func _enter_tree() -> void:
	if _themed.get_parent() != null:
		return
	var scale := Look.display_scale(self)
	custom_minimum_size.y = Look.px(self, MIN_HEIGHT)
	var room := StyleBoxFlat.new()
	room.bg_color = Look.BG
	add_theme_stylebox_override("panel", room)
	_themed.theme = DockTheme.build(scale)
	_themed.add_theme_constant_override("separation", 0)
	_themed.add_child(_top_bar)
	_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_themed.add_child(_empty)
	_main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size.x = Look.px(self, PREVIEW_MIN_WIDTH)
	_main.add_child(_preview)
	_main.add_child(_build_browser())
	_themed.add_child(Look.margin(self, _main, PANE_MARGIN))
	_themed.get_child(-1).size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_themed)
	_show_state()


func setup(favourites) -> void:
	_favourites = favourites


## Scan the project for packs again (the plugin calls this when the FileSystem changes).
func reload() -> void:
	var owned := Library.index_files()
	var fresh := Library.from_indexes(owned) + Trials.entries(owned)
	if fresh == _entries and not _entries.is_empty():
		return   # an unrelated file changed: keep the cards playing
	_entries = fresh
	_grid.set_entries(_entries)
	_grid.show_favourites(_favourite_ids())
	_show_counts()
	_refilter()
	_show_state()
	if _chosen.is_empty() and not _entries.is_empty():
		_choose(_entries[0])
	show_pack(_pending_pack, _pending_scene)


## Filter to the pack titled `title` (after installing it) and preview its effect whose scene is `scene` (else its
## first); remembered until a scan lists it.
func show_pack(title: String, scene: String = "") -> void:
	_pending_pack = title
	_pending_scene = scene
	for pack in Library.packs(_entries):
		if pack[0] != title:
			continue
		var found := {}
		for entry in _entries:
			if entry["pack"] == title and (found.is_empty() or entry["scene"] == scene):
				found = entry
		if scene != "" and found.get("scene", "") != scene:
			return   # the pack is listed but the new effect isn't yet: wait for the next scan
		_pending_pack = ""
		_pending_scene = ""
		_filters.choose("pack", title)
		_choose(found)
		return


## What the running game reported and what was tuned in it, for the plugin's debugger wire (live_debugger.gd).
func live_sites() -> LiveSites:
	return _live_sites


## Whether the Live panel is showing in the browser's place.
func is_live_open() -> bool:
	return _live.visible


## The playback speed effects are added at: the preview's Speed.
func speed() -> float:
	return _preview.speed()


## Active piece/layer customizations from the Pieces panel.
func customizations() -> Dictionary:
	return _pieces.customizations(_preview.sheet())


## The Scene tree's selection, for the "Selected node" line. `three_d`: it is a 3D node, so effects go in as
## AnvilFXEffect3D billboards, the preview shows them in 3D and Copy code writes spawn3d().
func set_target(node_name: String, blocked_reason: String = "", three_d: bool = false) -> void:
	_three_d = three_d
	_actions.set_target(node_name, blocked_reason, three_d)
	_preview.set_three_d(three_d)
	_pieces.set_three_d(three_d)
	_show_actions()


func _build_browser() -> Control:
	_browser.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browser.custom_minimum_size.x = Look.px(self, BROWSER_MIN_WIDTH)
	_browser.size_flags_stretch_ratio = BROWSER_STRETCH
	_browser.add_child(_filters)
	_browser.add_child(_palette)
	_browser.add_child(_grid)
	_pieces.visible = false
	_browser.add_child(_pieces)
	_live.visible = false
	_browser.add_child(_live)
	_browser.add_child(HSeparator.new())
	_browser.add_child(_actions)
	return _browser


## An empty project sees only the empty stage.
func _show_state() -> void:
	var has_packs := not _entries.is_empty()
	_empty.visible = not has_packs
	_main.get_parent().visible = has_packs


## The Pieces panel takes the browser's place while it is open; the stage stays in view to show what each slider does.
func _show_pieces(open: bool) -> void:
	if open:
		_live.visible = false
	_pieces.visible = open
	_show_browser()


## The Live panel takes the browser's place the same way, closing the Pieces panel.
func _show_live(open: bool) -> void:
	if open and _pieces.visible:
		_preview.close_pieces()
	_live.visible = open
	_show_browser()


func _show_browser() -> void:
	var browsing := not _pieces.visible and not _live.visible
	_filters.visible = browsing
	_palette.visible = browsing
	_grid.visible = browsing


## A live site was picked: put its effect on the stage, so its look is there beside the sliders.
func _show_live_effect(what: String) -> void:
	for entry in _entries:
		if entry["id"] == what.get_slice("/", 0) or entry["scene"] == what:
			if entry != _chosen:
				_choose(entry)
			return


func _show_actions() -> void:
	_actions.show_state(not _chosen.is_empty(), speed(), _pieces.splits(_preview.sheet()), Trials.buy_label(_chosen)
			if Trials.is_trial(_chosen) else "")


func _add_chosen() -> void:
	if not _chosen.is_empty():
		add_effect.call(Library.scene_for(_chosen, _preview.sheet()))


## Open the chosen trial's store page.
func _buy_chosen() -> void:
	var url := Trials.store_url(_chosen, "buy")
	if url != "":
		OS.shell_open(url)


## Put the AnvilFX.spawn() code for the chosen effect, sheet, speed and customizations on the clipboard.
func _copy_chosen() -> void:
	if _chosen.is_empty() or Trials.is_trial(_chosen):
		return   # a trial is not in the game's pack list, so spawn() could not find it
	DisplayServer.clipboard_set(SpawnCode.spawn_code(_chosen, _preview.sheet(), speed(), customizations(), _three_d,
			_preview.event_names()))
	_actions.flash_copied()


## Match every effect to the screenshot at `path` (an OS path or res://). False if it is not a readable image.
func match_screenshot(path: String) -> bool:
	var colours := GamePalette.extract_file(path)
	if colours.is_empty():
		return false
	_keep_palette(colours)
	return true


## Image files dropped on the editor from outside Godot: matched when dropped on this dock. False if not taken.
func take_dropped_images(files: PackedStringArray) -> bool:
	var images := Array(files).filter(GamePalette.is_image)
	if images.is_empty() or not is_visible_in_tree() or not get_global_rect().has_point(get_global_mouse_position()):
		return false
	return match_screenshot(images[0])


func _keep_palette(colours: PackedColorArray) -> void:
	var strength := GamePalette.strength() if not GamePalette.colours().is_empty() else GamePalette.DEFAULT_STRENGTH
	GamePalette.store(colours, strength)
	save_settings.call()
	_palette.show_palette(colours, strength)
	if colours.is_empty():
		_show_before(false)


## The before and after view: every card and the stage as made (`before`), or in the game's palette.
func _show_before(before: bool) -> void:
	_grid.set_recoloured(not before)
	_preview.set_recoloured(not before)


func _choose_screenshot() -> void:
	if _screenshot_dialog == null:
		_screenshot_dialog = EditorFileDialog.new()
		_screenshot_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_screenshot_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
		_screenshot_dialog.title = "Match your game: choose a screenshot"
		_screenshot_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Screenshot")
		_screenshot_dialog.file_selected.connect(func(path: String) -> void: match_screenshot(path))
		add_child(_screenshot_dialog)
	_screenshot_dialog.popup_file_dialog()


func _open_import() -> void:
	if _import == null:
		_import = ImportDialog.new()
		_import.import_requested.connect(func(source: String, settings: Dictionary) -> void:
			import_sheet.call(source, settings))
		add_child(_import)
	_import.open()


func _open_order() -> void:
	if _order == null:
		_order = OrderDialog.new()
		_order.capture_view = capture_view
		_order.order_requested.connect(_send_order)
		add_child(_order)
	_order.open()


## Open the private order form with the answers filled in; show the screenshot's file so it can be dropped there.
func _send_order(order: Dictionary) -> void:
	OS.shell_open(CustomOrder.form_url(order, Brand.version(), Engine.get_version_info()["string"]))
	if order["screenshot"] != "":
		OS.shell_show_in_file_manager(order["screenshot"])


func _browse() -> void:
	if _dialog == null:
		_dialog = EditorFileDialog.new()
		_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
		_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
		_dialog.title = "Install AnvilFX packs"
		_dialog.add_filter("*.zip", "AnvilFX pack (as downloaded)")
		_dialog.files_selected.connect(func(paths: PackedStringArray) -> void: install_packs.call(paths))
		add_child(_dialog)
	_dialog.popup_file_dialog()


static func _zips(data: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if data is Dictionary and data.get("type") == "files":
		for path in data.get("files", []):
			if String(path).get_extension().to_lower() == "zip":
				out.append(path)
	return out


func _shortcut_input(event: InputEvent) -> void:
	if _is_search_shortcut(event) and _has_keyboard() and _filters.is_visible_in_tree():
		_filters.focus_search()
		get_viewport().set_input_as_handled()


static func _is_search_shortcut(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F \
			and event.is_command_or_control_pressed() and not event.shift_pressed and not event.alt_pressed


## The dock owns Ctrl+F only while the person works in it, so the editor's own Find keeps working everywhere else.
func _has_keyboard() -> bool:
	if not is_visible_in_tree():
		return false
	var focus := get_viewport().gui_get_focus_owner()
	return (focus != null and is_ancestor_of(focus)) or get_global_rect().has_point(get_global_mouse_position())


static func _images(data: Variant) -> Array:
	if data is Dictionary and data.get("type") == "files":
		return Array(data.get("files", [])).filter(GamePalette.is_image)
	return []


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return not _zips(data).is_empty() or not _images(data).is_empty()


## A zip installs; a picture (from the FileSystem dock) becomes the game's palette.
func _drop_data(_at: Vector2, data: Variant) -> void:
	if not _zips(data).is_empty():
		install_packs.call(_zips(data))
	else:
		match_screenshot(_images(data)[0])


func _favourite_ids() -> Array:
	return _favourites.ids() if _favourites else []


func _show_counts() -> void:
	var favourite_count := Library.filter(_entries, "favourites", "", "", _favourite_ids()).size()
	var unique_count := Library.filter(_entries, "all", "", "", []).size()   # an id found twice shows once
	_filters.show_counts(unique_count, favourite_count, Library.packs(_entries), Library.categories(_entries))
	_filters.choose(_filter[0], _filter[1])


func _on_filter(kind: String, value: String) -> void:
	_filter = [kind, value]
	_refilter()


func _refilter() -> void:
	var shown := Library.filter(_entries, _filter[0], _filter[1], _filters.query(), _favourite_ids())
	_grid.show_only(shown)
	_filters.show_count(shown.size())


func _choose(entry: Dictionary) -> void:
	_chosen = entry
	_grid.select(Grid.key(entry))
	_preview.show_entry(entry)
	_show_actions()


func _on_favourite(id: String) -> void:
	if _favourites == null:
		return
	_favourites.toggle(id)
	_grid.show_favourites(_favourite_ids())
	_show_counts()
	_refilter()
