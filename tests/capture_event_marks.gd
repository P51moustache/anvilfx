extends SceneTree
## Renders the dock's stage and player controls with shell-impact held on its impact frame, so the event tick on the
## scrubber can be looked at: capture/event_marks.png. Needs a GPU (not --headless):
## godot --path . -s tests/capture_event_marks.gd

const DockTheme = preload("res://addons/anvilfx/dock/dock_theme.gd")
const Stage = preload("res://addons/anvilfx/dock/stage.gd")
const Transport = preload("res://addons/anvilfx/dock/transport.gd")
const SIZE = Vector2i(560, 360)
const SCALE = 2.0   # as on a Retina screen
const IMPACT_FRAME = 3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = SIZE * int(SCALE)
	var panel := PanelContainer.new()
	panel.theme = DockTheme.build(SCALE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var stage := Stage.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(stage)
	var transport := Transport.new()
	transport.attach(stage)
	column.add_child(transport)
	root.add_child(panel)
	var effect = stage.show_effect("res://effects/anvilfx-starter/shell-impact/effect.json", "", false)
	for i in 10:
		await process_frame
	effect.seek_frame(IMPACT_FRAME)
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://capture"))
	root.get_texture().get_image().save_png("res://capture/event_marks.png")
	print("saved capture/event_marks.png")
	quit()
