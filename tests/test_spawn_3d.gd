extends SceneTree
## Headless checks for AnvilFX.spawn3d(): godot --headless -s tests/test_spawn_3d.gd (exits 1 on a failure).

const Pool = preload("res://addons/anvilfx/effect_pool.gd")
const Spawn3D = preload("res://addons/anvilfx/spawn_3d.gd")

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
	var stage := Node3D.new()
	root.add_child(stage)
	current_scene = stage
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(0, 2, 8)
	camera.current = true

	await _plain_spawn()
	await _options()
	await _pooled()
	await _shake(camera)
	await _events()
	_errors()

	print("spawn3d tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


# an id spawns a playing 3D billboard at the point, carrying the 2D scene's effect, and frees itself at the end
func _plain_spawn() -> void:
	var node := AnvilFX.spawn3d("shell-impact", Vector3(1, 0, 2))
	_check(node is AnvilFXEffect3D, "spawn3d by id gives an AnvilFXEffect3D")
	_check(node.is_inside_tree() and node.is_playing(), "spawned node plays")
	_check(node.global_position == Vector3(1, 0, 2), "placed at the point")
	_check(node.effect != null and node.effect.resource_path.ends_with("shell-impact/effect.json"), "effect carried")
	_check(node.free_when_finished and not Pool.is_pooled(node), "one-shot frees itself")
	await _frames(2)
	_check(node.layer_quads().size() == 3, "draws the effect's 3 layer quads (%d)" % node.layer_quads().size())
	var ended := [0]
	node.finished.connect(func(): ended[0] += 1)
	await _frames(240)
	_check(ended[0] == 1 and not is_instance_valid(node), "one-shot finishes and frees itself")

	var sheet := AnvilFX.spawn3d("pulse-laser/hit", Vector3.ZERO)
	_check(sheet != null and sheet.sheet == "hit", "\"id/sheet\" spawns that one sheet")
	_check(Spawn3D.scene_3d(load(AnvilFX.scene_path("shell-impact"))) == Spawn3D.scene_3d(load(AnvilFX.scene_path("shell-impact"))),
			"each 2D scene's 3D twin is made once")
	sheet.free()


func _options() -> void:
	var node := AnvilFX.spawn3d("shell-impact", Vector3.ZERO, {"scale": 2.0, "direction": Vector3(0, 0, -1),
			"rotation": 0.5, "loop": true, "modulate": Color.RED, "billboard": AnvilFXEffect3D.Billboard.UPRIGHT,
			"pixel_size": 0.01, "depth_pull": 0.0, "holdout": 0.3, "speed": 2.0, "facing": -1,
			"layers": {"light": false}, "pieces": {"scuff": false}})
	_check(node.scale == Vector3(2, 2, 2), "scale is even in 3D")
	_check(node.aim == Vector3(0, 0, -1) and is_equal_approx(node.roll, 0.5), "direction aims, rotation rolls")
	_check(node.repeat == AnvilFXEffect.Repeat.LOOP and not node.free_when_finished, "loop repeats and keeps the node")
	_check(node.modulate == Color.RED and node.billboard == AnvilFXEffect3D.Billboard.UPRIGHT, "tint and billboard")
	_check(node.pixel_size == 0.01 and node.depth_pull == 0.0, "pixel_size and depth_pull")
	_check(node.holdout_opacity == 0.3 and node.speed_scale == 2.0 and node.flip_h, "playback options as in 2D")
	_check(not node.is_layer_enabled("light") and not node.is_piece_enabled("scuff"), "layer and piece overrides")
	var tinted := AnvilFX.spawn3d("shell-impact", Vector3.ZERO, {"modulate": Color.RED,
			"billboard": AnvilFXEffect3D.Billboard.UPRIGHT})
	await _frames(2)
	var shown := tinted.layer_quads().filter(func(quad): return quad.visible)
	_check(not shown.is_empty(), "spawned effect shows its quads")
	for quad in shown:
		var material := (quad as MeshInstance3D).material_override as ShaderMaterial
		_check(material.get_shader_parameter("billboard") == AnvilFXEffect3D.Billboard.UPRIGHT, "billboard reaches the shader")
		_check(material.get_shader_parameter("tint") == Color.RED, "tint reaches the shader")
	await _frames(240)
	_check(is_instance_valid(node) and node.is_playing(), "looping effect keeps playing")
	AnvilFX.release(node)
	await _frames(1)
	_check(not is_instance_valid(node), "release frees an unpooled node")


func _pooled() -> void:
	var pool = Pool.of(self)
	var scene := Spawn3D.scene_3d(load(AnvilFX.scene_path("shell-impact")))
	var first := AnvilFX.spawn3d("shell-impact", Vector3(1, 2, 3), {"pool": true, "scale": 2.0, "modulate": Color.RED,
			"billboard": AnvilFXEffect3D.Billboard.FIXED, "direction": Vector3.UP, "layers": {"light": false}})
	_check(first != null and Pool.is_pooled(first) and first.is_playing(), "pooled spawn3d plays")
	await _frames(240)
	_check(is_instance_valid(first) and not first.is_inside_tree(), "finished pooled node left the tree, not freed")
	_check(pool.idle_count(scene) == 1, "finished 3D node is idle in the pool")

	var second := AnvilFX.spawn3d("shell-impact", Vector3(5, 0, 5), {"pool": true})
	_check(second == first, "next spawn3d reuses the idle node")
	_check(second.is_inside_tree() and second.is_playing(), "reused node plays")
	_check(second.scale == Vector3.ONE and second.modulate == Color.WHITE, "scale and tint reset")
	_check(second.billboard == AnvilFXEffect3D.Billboard.FACE_CAMERA and second.aim == Vector3.ZERO, "3D settings reset")
	_check(second.is_layer_enabled("light"), "layer override reset")
	_check(second.global_position == Vector3(5, 0, 5), "reused node placed")
	AnvilFX.release(second)

	AnvilFX.warm3d(["shell-impact"], 4)
	_check(pool.idle_count(scene) == 4, "warm3d fills the pool with 3D nodes")


func _shake(camera: Camera3D) -> void:
	AnvilFX.spawn3d("shell-impact", Vector3.ZERO, {"shake": 10.0})
	var moved := false
	for i in 6:
		await process_frame
		moved = moved or camera.h_offset != 0.0 or camera.v_offset != 0.0
	_check(moved, "shake moves the Camera3D's offset")
	await _frames(60)
	_check(camera.h_offset == 0.0 and camera.v_offset == 0.0, "shake puts the Camera3D back")


## The impact frame reaches 3D code: on_event hears it, juice_on holds the hit-stop until it.
func _events() -> void:
	var heard: Array[String] = []
	var node := AnvilFX.spawn3d("shell-impact", Vector3.ZERO, {"on_event": func(name): heard.append(name)})
	node.free_when_finished = false
	await node.finished
	_check("impact" in heard, "spawn3d on_event hears the impact: %s" % [heard])
	node.queue_free()

	var scale_at_impact := [-1.0]
	node = AnvilFX.spawn3d("shell-impact", Vector3.ZERO, {"hit_stop": 0.05, "juice_on": "impact"})
	_check(is_equal_approx(Engine.time_scale, 1.0), "no 3D hit-stop at spawn with juice_on")
	node.event.connect(func(_n): scale_at_impact[0] = Engine.time_scale)   # after the juice hook, so it sees it
	await _frames(240)
	_check(scale_at_impact[0] >= 0.0 and scale_at_impact[0] < 1.0,
			"spawn3d juice_on starts the hit-stop on the impact: %s" % scale_at_impact[0])


func _errors() -> void:
	var problems := Spawn3D.unknown_options({"z_index": 3, "split_pieces": true, "colour": 1, "scale": 2.0})
	_check(problems.size() == 3, "z_index, split_pieces and typos are reported, known options are not")
	_check("2D only" in problems[0] and "2D only" in problems[1], "2D-only options say why")
	_check(Spawn3D.unknown_options({"sound": null, "on_event": null, "juice_on": "impact"}).is_empty(),
			"sound, on_event and juice_on are 3D options")
	_check(AnvilFX.spawn3d("no-such-effect", Vector3.ZERO) == null, "unknown id gives null")
