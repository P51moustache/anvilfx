extends SceneTree
## Headless checks for batched effects (AnvilFX.batch, effect_batch.gd, batch_plan.gd):
## godot --headless -s tests/test_batch.gd (exits 1 on a failure). What the shader draws is checked on a GPU by
## tests/capture_batch.gd; here the plan it follows is held to the node players frame by frame.

const Plan = preload("res://addons/anvilfx/batch/batch_plan.gd")
const SheetPlayer = preload("res://addons/anvilfx/sheet_player.gd")
const SamplePlayer = preload("res://addons/anvilfx/sample_player.gd")
const STEP_MS = 5.0   # finer than a 60 fps frame, so every frame change is seen

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _run() -> void:
	var stage := Node2D.new()
	root.add_child(stage)
	current_scene = stage
	for id in ["shell-impact", "shell-impact/puff", "pulse-laser", "pulse-laser/flight", "repair-beam", "command-ping"]:
		_same_as_nodes(id, stage)
	_plan_refusals()
	await _batch_copies(stage)
	await _batch_loops(stage)
	_batch_space(stage)
	print("batch tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


## Every layer the batch plan draws shows the frame, quad and fade the node player shows, at every moment of a pass.
func _same_as_nodes(id: String, stage: Node) -> void:
	var node: AnvilFXEffect = load(AnvilFX.scene_path(id)).instantiate()
	node.autoplay = false
	stage.add_child(node)
	var plan := Plan.build(node.effect.data, node.effect.resource_path.get_base_dir(), node.sheet)
	_check(not plan.has("error"), "%s plans (%s)" % [id, plan.get("error", "")])
	if plan.has("error"):
		node.free()
		return
	var sprites := _sprites(node._player)
	_check(sprites.size() == plan["layers"].size(), "%s: a plan layer per sprite (%d, %d)" % [id, plan["layers"].size(), sprites.size()])
	var to_effect := node.get_global_transform().affine_inverse()
	var mismatches := 0
	var ms := 0.0
	while ms < float(plan["life_ms"]) + 50.0:
		_seek(node._player, ms)
		for i in mini(sprites.size(), plan["layers"].size()):
			var layer: Dictionary = plan["layers"][i]
			var sprite: Sprite2D = sprites[i]
			var shown := sprite.is_visible_in_tree()
			var at := Plan.pass_ms(plan, ms)
			var want := Plan.frame_at(layer, at) if at >= 0.0 else -1
			var fade := Plan.interp(layer["opacity"], at, 1) if not layer["opacity"].is_empty() and at >= 0.0 else 1.0
			want = want if fade > 0.002 else -1
			var got := _frame_of(sprite, layer) if shown else -1
			var rect: Rect2 = (to_effect * sprite.get_global_transform()) * sprite.get_rect()
			var placed := not shown or rect.position.distance_to(Plan.rect_at(layer, at).position) < 0.01 \
					and rect.size.distance_to(Plan.rect_at(layer, at).size) < 0.01
			var node_fade := float((sprite.material as ShaderMaterial).get_shader_parameter("opacity"))
			if got != want or not placed or (shown and absf(node_fade - fade) > 0.001):
				if mismatches < 3:
					printerr("  %s layer %d at %.0f ms: node frame %d rect %s fade %.3f, plan frame %d rect %s fade %.3f" % [
						id, i, ms, got, rect, node_fade, want, Plan.rect_at(layer, at), fade])
				mismatches += 1
		ms += STEP_MS
	_check(mismatches == 0, "%s: plan matches the node player (%d mismatches)" % [id, mismatches])
	node.free()


## The player's sprites in draw order (a sample's tracks in order, each sheet's layers in order).
func _sprites(player: Node) -> Array:
	var out: Array = []
	if player is SamplePlayer:
		for pair in player._tracks:
			out.append_array(_sprites(pair[1]))
	else:
		out.append_array(player._sprites)
	return out


func _seek(player: Node, ms: float) -> void:
	player.time_ms = ms
	player.playing = true
	if player is SamplePlayer:
		player._update()
		player.visible = ms < player._total_duration_ms()
	else:
		var index: int = player.frame_at(ms)
		player.visible = index >= 0
		if index >= 0:
			player.show_frame(index)


func _frame_of(sprite: Sprite2D, layer: Dictionary) -> int:
	var cell: Vector2 = layer["cell"]
	var at := sprite.region_rect.position / cell
	return int(at.y) * int(layer["columns"]) + int(at.x)


func _plan_refusals() -> void:
	var data: Dictionary = load("res://effects/anvilfx-starter/repair-beam/effect.json").data.duplicate(true)
	data["sample"]["tracks"][0]["crop"] = [[0.0, 0.0], [100.0, 1.0]]
	_check(Plan.build(data, "res://effects/anvilfx-starter/repair-beam").has("error"), "a crop curve is refused")
	_check(Plan.build(data, "res://x", "nope").has("error"), "a missing sheet is refused")
	_check(AnvilFX.batch("no-such-effect") == null, "an unknown effect gives no batch")


## Copies carry their own place, angle, size, tint, speed and frame; ended copies free their slot for the next.
func _batch_copies(stage: Node) -> void:
	var hits := AnvilFX.batch("shell-impact", {"capacity": 4, "z_index": 7, "holdout": 0.5})
	_check(hits != null and hits.get_parent() == stage, "batch goes under the current scene")
	_check(hits.z_index == 7 and not hits.z_as_relative, "batch z_index is absolute")
	_check(hits.get_child_count() == 3, "one drawn node per layer: scuff holdout, scuff light, puff light (%d)" % hits.get_child_count())
	var holdout: ShaderMaterial = hits.get_child(0).material
	_check(is_equal_approx(float(holdout.get_shader_parameter("opacity")), 0.5), "holdout option fades the holdout layer")
	var a := hits.spawn(Vector2(10, 20), {"direction": Vector2.DOWN, "scale": 2.0, "modulate": Color.RED, "speed": 2.0})
	var copy := hits.instance(a)
	_check(copy["transform"].origin == Vector2(10, 20), "copy placed")
	_check(is_equal_approx(copy["transform"].get_rotation(), PI / 2), "copy turned by direction")
	_check(copy["transform"].get_scale().is_equal_approx(Vector2(2, 2)), "copy sized")
	_check(copy["modulate"] == Color.RED and copy["speed"] == 2.0, "copy tinted and sped up")
	var b := hits.spawn(Vector2.ZERO, {"facing": -1.0, "frame": 6})
	_check(hits.instance(b)["transform"].is_equal_approx(Transform2D(0.0, Vector2(-1, 1), 0.0, Vector2.ZERO)), "facing mirrors the copy")
	_check(is_equal_approx(hits.now_ms() - hits.instance(b)["start_ms"], 100.0), "frame 6 at 60 fps starts 100 ms in")
	for i in 6:   # past capacity 4: it grows, the copies already playing keep their ids
		hits.spawn(Vector2(i, 0))
	_check(hits.capacity() == 8 and hits.alive_count() == 8, "grows past capacity (%d, %d alive)" % [hits.capacity(), hits.alive_count()])
	_check(hits.instance(a)["modulate"] == Color.RED, "growing keeps the copies playing")
	await _frames(40)   # a 300 ms one-shot ends
	_check(hits.alive_count() == 0, "one-shot copies end by themselves (%d alive)" % hits.alive_count())
	var c := hits.spawn(Vector2(1, 1))
	_check(c != a and (c & (AnvilFXBatch.MAX_CAPACITY - 1)) < 8, "an ended copy's slot is reused")
	hits.release(a)   # a stale id: must not end the copy now in a reused slot
	_check(hits.alive_count() == 1, "a stale id is ignored")
	hits.release(c)
	_check(hits.alive_count() == 0 and hits.instance(c)["released"], "release ends a copy at once")
	hits.queue_free()


## A looping effect's copies play until released; move() carries one along.
func _batch_loops(stage: Node) -> void:
	var bolts := AnvilFX.batch("pulse-laser/flight")
	_check(bolts != null and bolts.loops(), "a looping sheet batches as looping")
	var bolt := bolts.spawn(Vector2.ZERO, {"scale": 1.5, "facing": -1.0})
	await _frames(90)
	_check(bolts.alive_count() == 1, "a looping copy outlives its pass")
	bolts.move(bolt, Vector2(50, 60), PI)
	var xf: Transform2D = bolts.instance(bolt)["transform"]
	_check(xf.is_equal_approx(Transform2D(PI, Vector2(-1.5, 1.5), 0.0, Vector2(50, 60))), "move places and turns it, keeping its size and mirror (%s)" % xf)
	bolts.release(bolt)
	_check(bolts.alive_count() == 0, "release ends a looping copy")
	bolts.queue_free()


## Points are global, as AnvilFX.spawn takes them, whatever the batch's parent is doing.
func _batch_space(stage: Node) -> void:
	var holder := Node2D.new()
	holder.position = Vector2(100, 0)
	stage.add_child(holder)
	var sparks := AnvilFX.batch("shell-impact/puff", {"parent": holder})
	var id := sparks.spawn(Vector2(130, 40))
	_check(sparks.instance(id)["transform"].origin == Vector2(30, 40), "a global point lands in the batch's space")
	holder.queue_free()
