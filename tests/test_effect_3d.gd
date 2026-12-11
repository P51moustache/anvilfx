extends SceneTree
## Headless checks for AnvilFXEffect3D: godot --headless -s tests/test_effect_3d.gd (exits 1 on a failure).
## The dummy renderer draws nothing, so these check what the quads are told: shader, place, frame, fade, shown.

const SHELL = "res://effects/anvilfx-starter/shell-impact/effect.json"
const MUL_3D = preload("res://addons/anvilfx/3d/mul.gdshader")
const ADD_3D = preload("res://addons/anvilfx/3d/add.gdshader")
const STARTER = "res://addons/anvilfx/starters/three_d.tscn"

var _failures := 0
var _stage: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _near(a: Variant, b: Variant) -> bool:
	if a is Vector2:
		return (a as Vector2).distance_to(b) < 0.001
	if a is Vector4:
		return (a as Vector4).distance_to(b) < 0.001
	return absf(float(a) - float(b)) < 0.001


func _param(quad: MeshInstance3D, name: String) -> Variant:
	return (quad.material_override as ShaderMaterial).get_shader_parameter(name)


func _effect(sheet: String = "") -> AnvilFXEffect3D:
	var node := AnvilFXEffect3D.new()
	node.effect = load(SHELL)
	node.sheet = sheet
	_stage.add_child(node)
	return node


func _run() -> void:
	_stage = Node3D.new()
	root.add_child(_stage)
	current_scene = _stage
	var camera := Camera3D.new()
	_stage.add_child(camera)
	await _check_layers()
	await _check_geometry()
	await _check_overrides()
	await _check_ending()
	_check_packing()
	await _check_starter()
	print("effect 3d tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


# one quad per layer sprite, each with its blend's 3D shader, in draw order
func _check_layers() -> void:
	var node := _effect()
	await _frames(2)
	var quads := node.layer_quads()
	_check(quads.size() == 3, "shell-impact draws 3 layer quads (got %d)" % quads.size())
	if quads.size() == 3:
		_check(_param(quads[0], "sheet") != null, "a quad samples its layer's sheet")
		var shaders := quads.map(func(q): return (q.material_override as ShaderMaterial).shader)
		_check(MUL_3D in shaders and ADD_3D in shaders, "multiply and additive layers keep their blends")
		_check(quads[2].sorting_offset > quads[0].sorting_offset, "later layers sort nearer")
		_check(quads.any(func(q): return q.visible), "a playing effect shows")
	node.free()


# the quad sits where the 2D sprite would, scaled to world units by pixel_size
func _check_geometry() -> void:
	var node := _effect("puff")
	node.pixel_size = 0.02
	await _frames(2)
	var quad := node.layer_quads()[0]
	# puff: 512 px cells drawn at 64 px (x0.125), pivot (256, 307.2): the top-left corner at (-32, -38.4) px
	_check(_near(_param(quad, "quad_a"), Vector4(-0.64, -0.768, 1.28, 0.0)), "corner and x edge in metres")
	_check(_near(_param(quad, "quad_b"), Vector2(0.0, 1.28)), "y edge in metres")
	var region: Vector4 = _param(quad, "region")
	_check(_near(region.z, 1.0 / 6.0) and _near(region.w, 1.0 / 3.0), "region is one cell of the 6x3 atlas")
	node.flip_h = true
	await _frames(1)
	_check(_near(_param(quad, "quad_a"), Vector4(0.64, -0.768, -1.28, 0.0)), "flip_h mirrors the quad")
	node.aim = Vector3(0, 0, -1)
	node.roll = 0.5
	node.billboard = AnvilFXEffect3D.Billboard.UPRIGHT
	await _frames(1)
	_check(_near(_param(quad, "aim"), Vector4(0, 0, -1, 0.5)) and _param(quad, "billboard") == 2, "aim and billboard reach the shader")
	_check(_near(node.bounds().size, Vector2(1.28, 1.28)), "bounds in metres")
	# auto depth pull: the 0.4 of the cell below the pivot, so the floor never cuts a ground hit
	_check(_near(_param(quad, "depth_pull"), 0.512), "auto depth pull reaches the effect's bottom")
	node.depth_pull = 0.0
	await _frames(1)
	_check(_near(_param(quad, "depth_pull"), 0.0), "depth pull can be turned off")
	node.free()


# layer, piece and tint overrides act on the 3D quads as on the 2D sprites
func _check_overrides() -> void:
	var node := _effect()
	node.set_layer_enabled("light", false)
	node.modulate = Color(1, 0, 0, 0.5)
	await _frames(2)
	var shown := node.layer_quads().filter(func(q): return q.visible)
	_check(shown.size() == 1 and (shown[0].material_override as ShaderMaterial).shader == MUL_3D, "a muted light layer hides its quads")
	if shown.size() == 1:
		_check(_param(shown[0], "tint") == Color(1, 0, 0, 0.5), "modulate tints the quads")
	node.reset_layers()
	node.set_piece_enabled("scuff", false)
	await _frames(1)
	_check(node.layer_quads().filter(func(q): return q.visible).size() == 1, "a disabled piece hides its quads")
	_check(not node.is_piece_enabled("scuff") and node.pieces.has("scuff"), "piece overrides reach the player")
	node.free()


# a one-pass effect hides, emits finished once, and frees itself when asked
func _check_ending() -> void:
	var node := _effect()
	node.free_when_finished = true
	var ended := [0]
	node.finished.connect(func(): ended[0] += 1)
	await _frames(240)
	_check(ended[0] == 1, "finished fired once (got %d)" % ended[0])
	_check(not is_instance_valid(node), "free_when_finished frees it")


# a saved node keeps its effect and settings, and saves none of its inner nodes
func _check_packing() -> void:
	var node := AnvilFXEffect3D.new()
	node.effect = load(SHELL)
	node.sheet = "scuff"
	node.holdout_opacity = 0.4
	node.set_piece_property("scuff", "scale", 1.5)
	node.pixel_size = 0.05
	var packed := PackedScene.new()
	_check(packed.pack(node) == OK, "an effect node packs")
	var copy := packed.instantiate() as AnvilFXEffect3D
	_check(copy != null and copy.effect != null and copy.sheet == "scuff", "effect and sheet saved")
	_check(copy.holdout_opacity == 0.4 and copy.pixel_size == 0.05, "settings saved")
	_check(_near(copy.get_piece_property("scuff", "scale"), 1.5), "piece overrides saved")
	_check(copy.get_child_count() == 0, "inner nodes not saved as children")
	node.free()
	copy.free()


# the 3D starter scene loads and its effects play
func _check_starter() -> void:
	var scene := (load(STARTER) as PackedScene).instantiate()
	_stage.add_child(scene)
	await _frames(3)
	var effects := scene.find_children("*", "Node3D", true, false).filter(func(n): return n is AnvilFXEffect3D)
	_check(effects.size() == 4, "starter has 4 effects (got %d)" % effects.size())
	for effect in effects:
		_check(effect.is_playing() and not effect.layer_quads().is_empty(), "%s plays" % effect.name)
	scene.free()
