extends SceneTree
## Renders the dock's Live panel with two sites from a running game, the first tuned (speed, shake, a warm tint), so
## its controls can be looked at: capture/live_panel.png. Needs a GPU (not --headless):
## godot --path . -s tests/capture_live_panel.gd

const DockTheme = preload("res://addons/anvilfx/dock/dock_theme.gd")
const LivePanel = preload("res://addons/anvilfx/dock/live_panel.gd")
const LiveSites = preload("res://addons/anvilfx/dock/live_sites.gd")
const LiveTune = preload("res://addons/anvilfx/live/live_tune.gd")
const SIZE = Vector2i(620, 380)
const SCALE = 2.0   # as on a Retina screen


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = SIZE * int(SCALE)
	var panel := PanelContainer.new()
	panel.theme = DockTheme.build(SCALE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sites := LiveSites.new()
	var live := LivePanel.new()
	live.use_sites(sites)
	panel.add_child(live)
	root.add_child(panel)
	sites.start_run()
	sites.receive(_report("shell-impact", "player.gd", 42, "_on_hit", 37, {"scale": 0.8, "hit_stop": 0.04}))
	sites.receive(_report("pulse-laser/muzzle", "gun.gd", 18, "fire", 212, {}))
	sites.tune(sites.sites()[0]["key"], "speed", 1.4)
	sites.tune(sites.sites()[0]["key"], "shake", 6.0)
	sites.tune(sites.sites()[0]["key"], "modulate", Color(1.0, 0.7, 0.45))
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://capture"))
	root.get_texture().get_image().save_png("res://capture/live_panel.png")
	print("saved capture/live_panel.png")
	quit()


func _report(what: String, file: String, line: int, function: String, count: int, code: Dictionary) -> Dictionary:
	var source := "res://" + file
	return {"key": LiveTune.key(what, {"source": source, "line": line}), "what": what, "source": source, "line": line,
			"function": function, "code": LiveTune.code_values(code), "count": count}
