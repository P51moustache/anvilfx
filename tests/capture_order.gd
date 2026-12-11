extends SceneTree
## Renders the dock with the "Order a custom effect" dialog open and filled in, for looking at the button and form:
## capture/order_dialog.png. Needs a GPU (not --headless): godot --path . -s tests/capture_order.gd

const Dock = preload("res://addons/anvilfx/dock/dock.gd")
const DOCK_SIZE = Vector2i(1500, 760)   # tall enough for the whole dialog with its buttons
const SCALE = 2   # as on a Retina screen
const SETTLE_FRAMES = 20   # lets the grid lay out and the dialog size itself
const BRIEF = "A green poison cloud that puffs up, lingers and fades, for my slime boss's attack. Pixel art, dark outline."


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = DOCK_SIZE * SCALE
	root.content_scale_factor = SCALE
	var dock := Dock.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dock)
	dock.reload()
	for i in SETTLE_FRAMES:
		await process_frame
	dock._open_order()
	dock._order.fill(BRIEF, "side", 64)
	for i in SETTLE_FRAMES:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://capture"))
	root.get_texture().get_image().save_png("res://capture/order_dialog.png")
	print("saved capture/order_dialog.png")
	quit()
