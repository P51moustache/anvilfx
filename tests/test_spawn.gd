extends SceneTree
## Headless checks for AnvilFX.spawn()'s options in 2D: godot --headless -s tests/test_spawn.gd (exits 1 on a failure).
## Pooling has its own test (test_pool.gd); spawn3d() has test_spawn_3d.gd.

const Pool = preload("res://addons/anvilfx/effect_pool.gd")
const Juice = preload("res://addons/anvilfx/juice.gd")

var _failures := 0
var _stage: Node2D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## Wait `seconds` of real time, whatever Engine.time_scale is.
func _real_seconds(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func _run() -> void:
	_stage = Node2D.new()
	root.add_child(_stage)
	current_scene = _stage

	_placement()
	_look()
	_pieces_and_layers()
	_sheets()
	await _timing()
	await _unscaled()
	await _juice()

	print("spawn tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


# where the node goes: the current scene, a parent, a moving attach point; aimed by direction or rotation
func _placement() -> void:
	var plain := AnvilFX.spawn("shell-impact", Vector2(10, 20))
	_check(plain != null and plain.get_parent() == _stage, "goes under the current scene by default")
	_check(plain.global_position == Vector2(10, 20) and plain.is_playing(), "placed at the point and playing")
	_check(plain.free_when_finished and not Pool.is_pooled(plain), "a one-shot frees itself")

	var holder := Node2D.new()
	_stage.add_child(holder)
	holder.position = Vector2(300, 0)
	var parented := AnvilFX.spawn("shell-impact", Vector2(5, 5), {"parent": holder})
	_check(parented.get_parent() == holder and parented.global_position == Vector2(5, 5), "parent: under it, at the global point")

	var muzzle := Node2D.new()
	_stage.add_child(muzzle)
	muzzle.position = Vector2(100, 50)
	var attached := AnvilFX.spawn("pulse-laser/muzzle", Vector2(110, 50), {"attach": muzzle})
	_check(attached.get_parent() == muzzle and attached.position == Vector2(10, 0), "attach: a child at the global point")
	muzzle.position += Vector2(20, 0)
	_check(attached.global_position == Vector2(130, 50), "attach: moves with its node")

	var down := AnvilFX.spawn("pulse-laser/hit", Vector2.ZERO, {"direction": Vector2(0, 3)})
	_check(is_equal_approx(down.global_rotation, PI / 2), "direction aims it (%f)" % down.global_rotation)
	var turned := AnvilFX.spawn("pulse-laser/hit", Vector2.ZERO, {"rotation": 0.5})
	_check(is_equal_approx(turned.global_rotation, 0.5), "rotation sets the global rotation")
	var both := AnvilFX.spawn("pulse-laser/hit", Vector2.ZERO, {"direction": Vector2.ZERO, "rotation": 0.5})
	_check(is_equal_approx(both.global_rotation, 0.5), "a zero direction falls back to rotation")
	var under_turned := AnvilFX.spawn("pulse-laser/hit", Vector2.ZERO, {"parent": holder, "rotation": 0.5})
	holder.rotation = 1.0
	_check(is_equal_approx(under_turned.rotation, 0.5), "rotation is global when spawned (local %f)" % under_turned.rotation)

	var left := AnvilFX.spawn("pulse-laser/hit", Vector2.ZERO, {"facing": -1.0})
	_check(left.flip_h and left._player.scale.x < 0.0, "facing below 0 mirrors it")
	var right := AnvilFX.spawn("pulse-laser/hit", Vector2.ZERO, {"facing": 1.0})
	_check(not right.flip_h and right._player.scale.x > 0.0, "facing 1 keeps it as made")


# size, tint, draw order, light and holdout, speed, trim and pause handling land on the node
func _look() -> void:
	var node := AnvilFX.spawn("shell-impact", Vector2.ZERO, {"scale": 2.0, "modulate": Color(1, 0, 0, 0.5),
			"z_index": 7, "holdout": 0.4, "light": 1.5, "speed": 0.5, "trim_start": 50.0, "trim_end": 30.0,
			"while_paused": true})
	_check(node.scale == Vector2(2, 2), "scale")
	_check(node.modulate == Color(1, 0, 0, 0.5), "modulate")
	_check(node.z_index == 7 and not node.z_as_relative, "z_index is absolute")
	_check(is_equal_approx(node.holdout_opacity, 0.4) and is_equal_approx(node._player.holdout_opacity, 0.4), "holdout reaches the player")
	_check(is_equal_approx(node.light_opacity, 1.5) and is_equal_approx(node._player.light_opacity, 1.5), "light reaches the player")
	_check(is_equal_approx(node.speed_scale, 0.5) and is_equal_approx(node._player.speed_scale, 0.5), "speed reaches the player")
	_check(node.trim_start_ms == 50.0 and node.trim_end_ms == 30.0, "trim_start and trim_end")
	_check(node._player.trim_start_ms == 50.0 and node._player.trim_end_ms == 30.0, "trims reach the player")
	_check(node.process_mode == Node.PROCESS_MODE_ALWAYS, "while_paused plays through a pause")
	var plain := AnvilFX.spawn("shell-impact", Vector2.ZERO)
	_check(plain.z_as_relative and plain.process_mode == Node.PROCESS_MODE_INHERIT, "no options leave draw order and pausing alone")

	var errors := AnvilFX.spawn("shell-impact", Vector2.ZERO, {"colour": Color.RED})
	_check(errors != null, "an unknown option is reported but the effect still plays")
	_check(AnvilFX.spawn("no-such-effect", Vector2.ZERO) == null, "an unknown id gives null")


# per-sheet piece and per-layer overrides, and unpacking into piece nodes
func _pieces_and_layers() -> void:
	var node := AnvilFX.spawn("shell-impact", Vector2.ZERO, {
		"pieces": {"scuff": false, "puff": {"scale": 1.3, "offset": Vector2(4, 0), "nonsense": 1}},
		"layers": {"holdout": false, "light": 0.25}})
	_check(not node.is_piece_enabled("scuff"), "pieces: false turns a sheet off")
	_check(is_equal_approx(node.get_piece_scale("puff"), 1.3) and node.get_piece_offset("puff") == Vector2(4, 0), "pieces: a Dictionary sets properties")
	_check(not node.pieces["puff"].has("nonsense"), "pieces: unknown keys are ignored")
	_check(node._player.pieces == node.pieces, "pieces reach the player")
	_check(not node.is_layer_enabled("holdout") and node.is_layer_enabled("light"), "layers: false turns a layer off")
	_check(is_equal_approx(node.get_layer_opacity("light"), 0.25), "layers: a number fades it")
	_check(node._player._layer_enabled == {"holdout": false}, "layer switches reach the player")

	var split := AnvilFX.spawn("shell-impact", Vector2.ZERO, {"split_pieces": true, "pool": true})
	var children := split.get_children().filter(func(c): return c is AnvilFXEffect)
	_check(children.size() == 2 and split._player == null, "split_pieces: one child effect per sheet (%d)" % children.size())
	_check(not Pool.is_pooled(split) and split.free_when_finished, "split_pieces is never pooled")
	_check(children.map(func(c): return c.sheet) == ["puff", "scuff"], "split pieces keep their sheets")
	var one := AnvilFX.spawn("pulse-laser/hit", Vector2.ZERO, {"split_pieces": true})
	_check(one._player != null and one.get_child_count() == 1, "split_pieces leaves a one-sheet effect whole")


# "id/sheet", the sheet option and bad names
func _sheets() -> void:
	var by_slash := AnvilFX.spawn("pulse-laser/hit", Vector2.ZERO)
	_check(by_slash != null and by_slash.sheet == "hit", "\"id/sheet\" plays that sheet")
	var by_option := AnvilFX.spawn("pulse-laser", Vector2.ZERO, {"sheet": "muzzle"})
	_check(by_option != null and by_option.sheet == "muzzle", "the sheet option plays that sheet")
	_check(AnvilFX.spawn("pulse-laser/no-such-sheet", Vector2.ZERO) == null, "an unknown sheet gives null")
	var whole := AnvilFX.spawn("pulse-laser", Vector2.ZERO)
	_check(whole.sheet == "" and whole.sheet_names().size() == 3, "an id alone plays the whole effect")
	var scene: PackedScene = load(AnvilFX.scene_path("shell-impact"))
	_check(AnvilFX.spawn(scene, Vector2.ZERO) != null, "a PackedScene spawns")
	_check(AnvilFX.spawn(scene.resource_path, Vector2.ZERO) != null, "a res:// path spawns")


# loop keeps a node alive; sustain holds a one-shot's middle; sustain_hold holds it until released
func _timing() -> void:
	var looping := AnvilFX.spawn("shell-impact", Vector2.ZERO, {"loop": true})
	_check(looping.repeat == AnvilFXEffect.Repeat.LOOP and not looping.free_when_finished, "loop: replays, you free it")
	var held := AnvilFX.spawn("shell-impact", Vector2.ZERO, {"sustain_hold": true})
	_check(held.sustain_hold and held._player.sustain_hold, "sustain_hold reaches the player")
	var sustained := AnvilFX.spawn("shell-impact", Vector2.ZERO, {"sustain": 1.0})
	_check(sustained.sustain_seconds == 1.0 and sustained._player.sustain_seconds == 1.0, "sustain reaches the player")
	var plain := AnvilFX.spawn("shell-impact", Vector2.ZERO)   # 300 ms as made
	await _real_seconds(0.6)
	_check(not is_instance_valid(plain), "a plain one-shot has ended by now")
	_check(is_instance_valid(sustained) and sustained.is_playing(), "sustain keeps a one-shot playing past its length")
	_check(is_instance_valid(held) and held.is_playing(), "sustain_hold holds it")
	_check(is_instance_valid(looping) and looping.is_playing(), "a looping effect is still playing")
	held.release_sustain()
	await _real_seconds(0.5)
	_check(not is_instance_valid(held), "release_sustain lets a held effect end and free itself")
	looping.queue_free()


# unscaled plays through a slowed Engine.time_scale; a plain effect slows with it
func _unscaled() -> void:
	var scaled := AnvilFX.spawn("command-ping/ping-move", Vector2.ZERO)   # 700 ms one-shot
	var unscaled := AnvilFX.spawn("command-ping/ping-move", Vector2.ZERO, {"unscaled": true})
	_check(unscaled.ignore_time_scale and unscaled._player.unscaled_time, "unscaled reaches the player")
	_check(not scaled.ignore_time_scale, "effects follow time_scale by default")
	Engine.time_scale = 0.02
	await _real_seconds(0.3)
	var slow_frame := scaled.current_frame()
	var real_frame := unscaled.current_frame()
	Engine.time_scale = 1.0
	_check(real_frame >= 10 and slow_frame <= 3, "unscaled keeps playing (frame %d), scaled crawls (frame %d)" % [real_frame, slow_frame])


# hit_stop freezes the game for a moment of real time; shake moves the current camera and puts it back
func _juice() -> void:
	var camera := Camera2D.new()
	_stage.add_child(camera)
	camera.make_current()
	await _frames(1)
	AnvilFX.spawn("shell-impact", Vector2.ZERO, {"hit_stop": 0.1, "shake": 6.0})
	_check(is_equal_approx(Engine.time_scale, Juice.DEFAULT_STOP_SCALE), "hit_stop slows the game (%f)" % Engine.time_scale)
	await _frames(3)
	var juices := root.get_children().filter(func(n): return n.get_script() == Juice)
	_check(juices.size() == 1, "hit_stop and shake in one spawn share one juice node (%d)" % juices.size())
	var moved := camera.offset
	_check(moved != Vector2.ZERO and absf(moved.x) <= 6.0 and absf(moved.y) <= 6.0, "shake moves the camera's offset within its strength on each axis (%s)" % moved)
	_check(camera.position == Vector2.ZERO, "shake leaves the camera's position alone")
	await _real_seconds(0.5)
	_check(Engine.time_scale == 1.0, "time scale is back after the hit-stop (%f)" % Engine.time_scale)
	_check(camera.offset == Vector2.ZERO, "the camera's offset is put back (%s)" % camera.offset)
