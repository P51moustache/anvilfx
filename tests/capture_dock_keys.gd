extends SceneTree
## Renders the whole dock after browsing it from the keyboard (Down from search, Right, Down), so the soft glow on the
## focused card can be looked at: capture/dock_keys.png. Needs a GPU (not --headless):
## godot --path . -s tests/capture_dock_keys.gd

const Dock = preload("res://addons/anvilfx/dock/dock.gd")
const DOCK_SIZE = Vector2i(1100, 600)
const SCALE = 2   # as on a Retina screen
const SETTLE_FRAMES = 20   # lets the grid lay out and the preview start


func _initialize() -> void:
	_run.call_deferred()


func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	root.push_input(event)


func _run() -> void:
	root.size = DOCK_SIZE * SCALE
	root.content_scale_factor = SCALE
	var dock := Dock.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dock.add_effect = func(_scene: String) -> void: pass
	root.add_child(dock)
	dock.reload()
	for i in SETTLE_FRAMES:
		await process_frame
	dock._filters._search.grab_focus()
	for keycode in [KEY_DOWN, KEY_RIGHT, KEY_DOWN]:
		_key(keycode)
	for i in SETTLE_FRAMES:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://capture"))
	root.get_texture().get_image().save_png("res://capture/dock_keys.png")
	print("saved capture/dock_keys.png")
	quit()
