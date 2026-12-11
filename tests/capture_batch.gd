extends SceneTree
## Draws each starter effect two ways at the same moments, the node player on the left and one batch copy on the
## right, writes capture/batch_compare.png and prints how far apart the two are (mean difference per pixel, 0-255).
## Then fills a screen with thousands of batched copies: capture/batch_crowd.png. Needs a GPU (not --headless):
## godot --path . -s tests/capture_batch.gd

const SheetPlayer = preload("res://addons/anvilfx/sheet_player.gd")
const EFFECTS = ["shell-impact", "pulse-laser", "repair-beam", "command-ping"]
const MOMENTS = [0.17, 0.33, 0.5, 0.75]   # shares of a pass
const CELL = Vector2(300, 200)
const ZOOM = 1.5
const BACKGROUND = Color(0.42, 0.44, 0.40)   # mid ground, so multiply holdouts and additive light both show
const SAME_ENOUGH = 2.0   # mean 0-255 difference a pixel may differ by (texture filtering, float rounding)
const CROWD = 4000
const CROWD_VIEW = Vector2i(1280, 720)

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	RenderingServer.set_default_clear_color(BACKGROUND)
	var view := _view(Vector2i(int(CELL.x * 2 * MOMENTS.size()), int(CELL.y * EFFECTS.size())))
	var stage := Node2D.new()
	view.add_child(stage)
	var cells := []
	for row in EFFECTS.size():
		for col in MOMENTS.size():
			var id: String = EFFECTS[row]
			var left := Vector2(col * 2 * CELL.x, row * CELL.y) + CELL / 2.0
			var right := left + Vector2(CELL.x, 0)
			var ms := _place_node(id, left, MOMENTS[col], stage)
			_place_batch(id, right, ms, stage)
			cells.append([id, ms, Rect2i(Vector2i(left - CELL / 2.0), Vector2i(CELL)), Rect2i(Vector2i(right - CELL / 2.0), Vector2i(CELL))])
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://capture"))
	image.save_png("res://capture/batch_compare.png")
	for cell in cells:
		var diff := _difference(image, cell[2], cell[3])
		print("%-13s %6.0f ms  node vs batch: %.2f" % [cell[0], cell[1], diff])
		if diff > SAME_ENOUGH:
			_failures += 1
	view.queue_free()
	await _crowd()
	print("batch capture: %s" % ("node and batch match" if _failures == 0 else "%d cells differ" % _failures))
	quit(1 if _failures else 0)


## An off-screen picture of exactly `size` px (a window would be clamped to the display and scaled by its DPI).
func _view(size: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	return view


## The node player frozen at `share` of its pass; returns that moment in ms.
func _place_node(id: String, at: Vector2, share: float, stage: Node) -> float:
	var node: AnvilFXEffect = load(AnvilFX.scene_path(id)).instantiate()
	node.autoplay = false
	node.process_mode = Node.PROCESS_MODE_DISABLED
	stage.add_child(node)
	node.position = at
	node.scale = Vector2.ONE * ZOOM
	var player = node._player
	var life: float = player._total_duration_ms() if player.has_method("_total_duration_ms") else player.frame_count() * 1000.0 / player.fps
	var ms := floorf(life * share)
	player.time_ms = ms
	player.playing = true
	player.visible = true
	if player is SheetPlayer:
		player.show_frame(player.frame_at(ms))
	else:
		player._update()
	return ms


## One batch copy at the same moment.
func _place_batch(id: String, at: Vector2, ms: float, stage: Node) -> void:
	var batch := AnvilFX.batch(id, {"parent": stage})
	batch.process_mode = Node.PROCESS_MODE_DISABLED
	batch.spawn(at, {"scale": ZOOM})
	batch._now_ms = ms


func _difference(image: Image, a: Rect2i, b: Rect2i) -> float:
	var total := 0.0
	for y in a.size.y:
		for x in a.size.x:
			var p := image.get_pixelv(a.position + Vector2i(x, y))
			var q := image.get_pixelv(b.position + Vector2i(x, y))
			total += absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b)
	return total * 255.0 / (3.0 * a.size.x * a.size.y)


## Thousands of copies of one effect at once, each its own place, angle, size, tint and frame.
func _crowd() -> void:
	var view := _view(CROWD_VIEW)
	var stage := Node2D.new()
	view.add_child(stage)
	var hits := AnvilFX.batch("shell-impact", {"parent": stage})
	hits.process_mode = Node.PROCESS_MODE_DISABLED
	var tints := [Color.WHITE, Color(1.0, 0.6, 0.3), Color(0.5, 0.8, 1.0), Color(1.0, 0.4, 0.8)]
	for i in CROWD:
		hits.spawn(Vector2(randf() * CROWD_VIEW.x, randf() * CROWD_VIEW.y), {"rotation": randf() * TAU,
				"scale": randf_range(0.5, 1.2), "modulate": tints[i % tints.size()], "frame": randi() % 15})
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("res://capture/batch_crowd.png")
	print("crowd: %d copies in %d draws" % [CROWD, hits.get_child_count()])
