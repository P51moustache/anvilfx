extends SceneTree
## Headless checks for reading effect.json: a sheet's grid, pivot, timing, layers and sustain window, and the
## names and overrides AnvilFXEffect builds from it: godot --headless -s tests/test_effect_json.gd (exits 1 on a failure).

const SheetPlayer = preload("res://addons/anvilfx/sheet_player.gd")
const SHELL = "res://effects/anvilfx-starter/shell-impact"
const ADD = preload("res://addons/anvilfx/add.gdshader")
const MUL = preload("res://addons/anvilfx/mul.gdshader")

var _failures := 0
var _shell: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_shell = SheetPlayer.load_effect(SHELL)
	_check(_shell.get("id") == "shell-impact" and _shell["sheets"].size() == 2, "load_effect reads effect.json")
	_check(SheetPlayer.load_effect("res://effects/no-such-effect").is_empty(), "a folder without one reads as {}")
	_sheet_layout()
	_frame_timing()
	_sustain_window()
	await _effect_node()
	print("effect.json tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


## A SheetPlayer set up from shell-impact's sheet `name`, with `changes` laid over its JSON.
func _player(name: String, changes: Dictionary = {}, draw_size := Vector2.ZERO) -> Node2D:
	var sheet: Dictionary = {}
	for each in _shell["sheets"]:
		if each["name"] == name:
			sheet = each.duplicate(true)
	sheet.merge(changes, true)
	var player := SheetPlayer.new()
	player.setup(sheet, SHELL, draw_size)
	return player


# grid, pivot and on-screen size place the drawn cell; layers keep their names and blends
func _sheet_layout() -> void:
	var scuff := _player("scuff")
	_check(scuff.frames == 18 and scuff.fps == 60.0 and not scuff.looping, "frames, fps and loop")
	_check(scuff._columns == 6 and scuff._cell == Vector2(512, 512), "grid columns and cell size")
	_check(scuff.layer_names() == PackedStringArray(["holdout", "light"]), "layer names in draw order")
	var shaders: Array = scuff._sprites.map(func(s): return (s.material as ShaderMaterial).shader)
	_check(shaders == [MUL, ADD], "multiply and additive blends pick their shaders")
	_check(scuff._sprites[0].texture != null, "layer textures load from the effect folder")
	# 512 px cells drawn at onScreenPx 64, pivot (256, 307.2) at the origin
	_check(scuff.bounds().is_equal_approx(Rect2(-32, -38.4, 64, 64)), "bounds from pivot and onScreenPx (%s)" % scuff.bounds())
	var beam := _player("puff", {}, Vector2(128, 64))
	_check(beam.bounds().size == Vector2(128, 64), "a given draw size stretches the cell")
	var unknown_blend := _player("puff", {"layers": [{"name": "x", "file": _shell["sheets"][0]["layers"][0]["file"], "blend": "screen"}]})
	_check((unknown_blend._sprites[0].material as ShaderMaterial).shader == preload("res://addons/anvilfx/mix.gdshader"),
			"an unknown blend draws as normal")
	for player in [scuff, beam, unknown_blend]:
		player.free()


# which frame shows when: trims, delay, piece speed, looping
func _frame_timing() -> void:
	var puff := _player("puff")   # 18 frames at 60 fps, 300 ms
	_check(puff.frame_at(0.0) == 0 and puff.frame_at(100.0) == 6 and puff.frame_at(299.0) == 17, "frame at a time")
	_check(puff.frame_at(300.0) == -1, "a one-shot is over after its last frame")
	puff.delay_ms = 50.0
	_check(puff.frame_at(40.0) == -2 and puff.frame_at(150.0) == 6, "delay_ms waits, then plays")
	puff.delay_ms = 0.0
	puff.piece_speed = 2.0
	_check(puff.frame_at(50.0) == 6, "piece speed plays faster")
	puff.piece_speed = 1.0
	puff.trim_start_ms = 100.0
	_check(puff.frame_count() == 12 and puff.frame_at(0.0) == 6, "trim_start skips frames")
	puff.trim_end_ms = 50.0
	_check(puff.frame_count() == 9 and puff.frame_at(150.0) == -1, "trim_end cuts frames off the end")
	puff.trim_end_ms = 5000.0
	_check(puff.frame_count() == 1, "an over-long trim leaves one frame")
	puff.free()
	var looping := _player("puff", {"loop": true})
	_check(looping.frame_at(300.0) == 0 and looping.frame_at(350.0) == 3, "a looping sheet wraps")
	looping.free()


# sustainMs bounds the middle window that sustain and sustain_hold replay
func _sustain_window() -> void:
	var as_made := _player("puff")
	_check(is_equal_approx(as_made._sustain_from_ms, 60.0) and is_equal_approx(as_made._sustain_to_ms, 195.0),
			"no sustainMs: 20-65 % of the length")
	var given := _player("puff", {"sustainMs": [100.0, 200.0]})
	_check(given._sustain_from_ms == 100.0 and given._sustain_to_ms == 200.0, "sustainMs read")
	var short := _player("puff", {"sustainMs": [100.0]})
	_check(is_equal_approx(short._sustain_from_ms, 60.0), "a malformed sustainMs falls back")
	given.sustain_seconds = 1.0
	var mid: int = given.frame_at(250.0)
	_check(mid >= 6 and mid <= 12, "sustain replays the middle window (frame %d)" % mid)
	_check(given.frame_at(1250.0) == 15 and given.frame_at(1300.0) == -1, "then plays the exit, late by the sustain")
	given.sustain_seconds = 0.0
	given.sustain_hold = true
	var held: int = given.frame_at(10000.0)
	_check(held >= 6 and held <= 12, "sustain_hold keeps it in the window (frame %d)" % held)
	for player in [as_made, given, short]:
		player.free()


# what AnvilFXEffect reads from effect.json, and its per-piece and per-layer overrides
func _effect_node() -> void:
	var node := AnvilFXEffect.new()
	node.effect = load(SHELL.path_join("effect.json"))
	root.add_child(node)
	_check(node.sheet_names() == PackedStringArray(["puff", "scuff"]), "sheet names")
	_check(node.layer_names() == PackedStringArray(["light", "holdout"]), "layer names across sheets, once each")
	_check(node.authored_fps() == 60.0 and node.frame_count() == 18, "fps and frames of the sample timeline")
	node.sheet = "scuff"
	_check(node.layer_names() == PackedStringArray(["holdout", "light"]), "one sheet's layer names")
	_check(node.frame_count() == 18 and node.is_playing(), "a sheet plays on its own")

	node.set_piece_property("scuff", "scale", 1.5)
	node.set_piece_property("scuff", "colour", Color.RED)
	_check(node.pieces == {"scuff": {"scale": 1.5}}, "piece property stored, unknown key ignored")
	_check(node._player.piece_scale == 1.5, "piece override reaches the sheet player")
	node.set_piece_property("scuff", "scale", 1)
	_check(node.pieces.is_empty(), "setting a default clears the override")
	node.set_layer_opacity("light", 5.0)
	_check(node.get_layer_opacity("light") == 2.0 and node.has_layer_overrides(), "layer opacity clamps to 2")
	node.set_layer_opacity("light", 1.0)
	_check(not node.has_layer_overrides(), "opacity 1 clears the override")
	node.holdout_opacity = -1.0
	_check(node.holdout_opacity == 0.0, "holdout clamps at 0")
	node.flip_h = true
	_check(node._player.scale.x < 0.0 and node.bounds().size.x > 0.0, "flip_h mirrors the player, bounds stay positive")

	node.sheet = "no-such-sheet"
	_check(node._player == null and node.frame_count() == 0 and node.bounds() == Rect2(), "an unknown sheet draws nothing")
	_check(AnvilFXEffect._piece_node_name("ping-attack") == "PingAttack" and AnvilFXEffect._piece_node_name("") == "Piece",
			"piece node names")
	node.queue_free()
	await process_frame
