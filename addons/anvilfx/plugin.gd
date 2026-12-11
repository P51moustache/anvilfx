@tool
extends EditorPlugin
## The AnvilFX editor dock: a bottom-panel tab that browses every AnvilFX pack in the project and adds an
## effect under the node selected in the Scene tree. The effects themselves need no plugin (effect.gd runs alone);
## this is the browser and the installer.
##
## Adding: the dock's Add button or a double-clicked card adds under the selected node; a card dragged into the 2D
## view adds where it lands, or into a 3D view where it meets the ground (DropZone). None of these opens the effect's
## scene. In a 3D scene the effect comes as an AnvilFXEffect3D billboard and Copy code writes AnvilFX.spawn3d().
##
## Starter scenes (starters/): a camera, a floor and stand-in units for top-down, isometric, side-view and 3D games,
## to open or instance as a place to try effects.
##
## Speed: the preview's Speed plays the effect faster or slower and says what that does at the frame rate it was
## painted for; effects added from the dock take that speed. Import sprite sheet: any PNG of frames in a grid
## becomes an effect in res://effects/imported/ (dock/sheet_import.gd).
##
## Live tuning: run the game (F5) and the dock's Live panel lists the effects it spawns, with Speed and Scale that
## change them in the running game; LiveDebugger carries that over Godot's debugger (live/live_link.gd in the game).
##
## Installing: drop a pack's zip, as downloaded, anywhere on the editor (or use the dock's Install pack button).
## Its packs go to res://effects/<pack>/. Godot also copies any dropped file into the FileSystem dock's folder; for a
## pack zip that copy is removed again, so a 200 MB download never ends up inside the game.
##
## Trying paid packs: a low-resolution copy of a paid pack ships in trials/ and shows in the dock as trial cards with a
## Buy button (dock/trials.gd). Trial effects wear a small watermark and are left out of exports (trial_export.gd).

const Dock = preload("dock/dock.gd")
const Favourites = preload("dock/favourites.gd")
const Placer = preload("dock/placer.gd")
const Installer = preload("dock/installer.gd")
const DropZone = preload("dock/drop_zone.gd")
const SheetImport = preload("dock/sheet_import.gd")
const Brand = preload("dock/brand.gd")
const PackManifest = preload("pack_manifest.gd")
const LiveDebugger = preload("dock/live_debugger.gd")
const TrialExport = preload("trial_export.gd")
const TOAST_INFO = 0      # EditorToaster.SEVERITY_INFO
const TOAST_WARNING = 1   # EditorToaster.SEVERITY_WARNING
const VIEWS_3D = 4        # the 3D editor can split into up to four views
const ORDER_VIEW_FILE = "anvilfx_order_view.png"   # the scene view attached to a custom effect order

var _dock: Dock
var _drop_zones: Array[DropZone] = []
var _debugger: LiveDebugger = null   # carries live tuning between the running game and the dock
var _trial_export := TrialExport.new()


func _enter_tree() -> void:
	_dock = Dock.new()
	_dock.setup(Favourites.new(EditorInterface.get_editor_settings()))
	_dock.add_effect = _add_effect
	_dock.install_packs = _install
	_dock.import_sheet = _import_sheet
	_dock.capture_view = _capture_view
	_dock.save_settings = func() -> void: ProjectSettings.save()
	add_control_to_bottom_panel(_dock, "AnvilFX").icon = Brand.glyph(_dock)
	_debugger = LiveDebugger.new(_dock.live_sites())
	add_debugger_plugin(_debugger)
	add_export_plugin(_trial_export)
	_add_drop_zone(EditorInterface.get_editor_viewport_2d())
	for i in VIEWS_3D:
		_add_drop_zone(EditorInterface.get_editor_viewport_3d(i))
	EditorInterface.get_selection().selection_changed.connect(_update_target)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_on_filesystem_changed)
	scene_changed.connect(func(_root: Node) -> void: _update_target())
	get_window().files_dropped.connect(_on_files_dropped)
	if not EditorInterface.get_resource_filesystem().is_scanning():
		_on_filesystem_changed()   # else the scan's filesystem_changed fills the dock, once new atlases are imported
	_update_target()


func _exit_tree() -> void:
	EditorInterface.get_selection().selection_changed.disconnect(_update_target)
	EditorInterface.get_resource_filesystem().filesystem_changed.disconnect(_on_filesystem_changed)
	get_window().files_dropped.disconnect(_on_files_dropped)
	remove_debugger_plugin(_debugger)
	_debugger = null
	remove_control_from_bottom_panel(_dock)
	remove_export_plugin(_trial_export)
	for zone in _drop_zones:
		zone.queue_free()
	_drop_zones.clear()
	_dock.queue_free()
	_dock = null


func _add_drop_zone(view: SubViewport) -> void:
	if view == null or not view.get_parent() is Control:
		return
	var zone := DropZone.new()
	zone.attach(view)
	zone.dropped.connect(_add_effect)
	_drop_zones.append(zone)


## Packs may have come or gone: refill the dock and keep the game's pack list (pack_manifest.gd) in step.
func _on_filesystem_changed() -> void:
	_dock.reload()
	PackManifest.update()


## The node an effect goes under: the one selected in the Scene tree, else the scene's root.
func _parent() -> Node:
	var root := EditorInterface.get_edited_scene_root()
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if root and not selected.is_empty() and (selected[0] == root or root.is_ancestor_of(selected[0])):
		return selected[0]
	return root


func _update_target() -> void:
	if _dock == null:
		return
	var parent := _parent()
	if parent == null:
		_dock.set_target("", "Open a scene to add effects to it")
	else:
		_dock.set_target(parent.name, "", parent is Node3D)


## Add the effect under the selected node (at `point` in the scene, when it was dropped there), at the dock's playback
## speed and with any piece/layer customizations from the preview pane.
func _add_effect(scene_path: String, point: Variant = null) -> void:
	var parent := _parent()
	var node := Placer.add(scene_path, parent, EditorInterface.get_edited_scene_root(), get_undo_redo(), point,
			_dock.speed(), _dock.customizations())
	if node:
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(node)


## Import a sprite sheet as an effect (res://effects/imported/), then show it in the dock once the rescan lists it.
func _import_sheet(source: String, settings: Dictionary) -> void:
	var result := SheetImport.write(source, settings)
	if not result["ok"]:
		_toast(result["error"], false)
		return
	_toast("Imported %s" % settings["title"], true)
	_dock.show_pack(SheetImport.PACK_TITLE, result["scene"])
	EditorInterface.get_resource_filesystem().scan()


## A picture of the scene view (3D when the edited scene is 3D) saved for a custom effect order; its OS path, or "".
func _capture_view() -> String:
	var scene := EditorInterface.get_edited_scene_root()
	var view: SubViewport = EditorInterface.get_editor_viewport_3d(0) if scene is Node3D \
			else EditorInterface.get_editor_viewport_2d()
	var image := view.get_texture().get_image()
	var path := OS.get_user_data_dir().path_join(ORDER_VIEW_FILE)
	if image == null or image.is_empty() or image.save_png(path) != OK:
		_toast("Could not take a picture of the scene view.", false)
		return ""
	return path


## Files dropped on the editor from the OS: install the AnvilFX pack zips among them.
func _on_files_dropped(files: PackedStringArray) -> void:
	var zips := PackedStringArray()
	for path in files:
		if not Installer.packs_in(path).is_empty():
			zips.append(path)
	if zips.is_empty():
		_dock.take_dropped_images(files)
		return
	var copies_in := EditorInterface.get_current_directory()
	_install(zips)
	_remove_copies.call_deferred(zips, copies_in)


func _install(zips: PackedStringArray) -> void:
	var last_title := ""
	for zip in zips:
		var result := Installer.install(ProjectSettings.globalize_path(zip) if zip.begins_with("res://") else zip)
		_toast(Installer.summary(result), result["ok"])
		if result["ok"]:
			last_title = result["packs"][-1]["title"]
	if last_title == "":
		return
	make_bottom_panel_item_visible(_dock)
	_dock.show_pack(last_title)
	EditorInterface.get_resource_filesystem().scan()


## Remove the copy Godot made of each dropped zip (same name and size, in the FileSystem dock's folder).
func _remove_copies(zips: PackedStringArray, folder: String) -> void:
	for zip in zips:
		var copy := ProjectSettings.globalize_path(folder.path_join(zip.get_file()))
		if copy == zip or not FileAccess.file_exists(copy):
			continue
		var original := FileAccess.open(zip, FileAccess.READ)
		var copied := FileAccess.open(copy, FileAccess.READ)
		if original and copied and original.get_length() == copied.get_length():
			copied.close()
			DirAccess.remove_absolute(copy)
	EditorInterface.get_resource_filesystem().scan()


func _toast(message: String, ok: bool) -> void:
	if EditorInterface.has_method("get_editor_toaster"):   # Godot 4.4+; called by name so 4.3 still parses this
		EditorInterface.call("get_editor_toaster").push_toast("AnvilFX: " + message, TOAST_INFO if ok else TOAST_WARNING)
	elif ok:
		print("AnvilFX: ", message)
	else:
		push_warning("AnvilFX: " + message)
