extends SceneTree
## Renders the dock filtered to the bundled trial pack (Fantasy Melee Combat), with one trial effect chosen, so the
## locked "try" cards, the watermarked preview and the Buy button can be looked at: capture/trials.png.
## Needs a GPU (not --headless): godot --path . -s tests/capture_trials.gd

const Dock = preload("res://addons/anvilfx/dock/dock.gd")
const DOCK_SIZE = Vector2i(1040, 600)   # fits a laptop screen, so the window is not clipped
const SCALE = 2   # as on a Retina screen
const SETTLE_FRAMES = 40   # lets the grid lay out and the previews reach a bright frame
const TRIAL_PACK = "Fantasy Melee Combat"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = DOCK_SIZE * SCALE
	root.content_scale_factor = SCALE
	var dock := Dock.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dock.add_effect = func(_scene: String) -> void: pass
	root.add_child(dock)
	dock.reload()
	dock.show_pack(TRIAL_PACK)
	for i in SETTLE_FRAMES:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://capture"))
	root.get_texture().get_image().save_png("res://capture/trials.png")
	print("saved capture/trials.png")
	quit()
