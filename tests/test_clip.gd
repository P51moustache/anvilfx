extends SceneTree
## Headless checks for what paid packs' samples carry beyond the starter: a track's "clipX" keys (a hard cut at a
## wall or edge, as shader uniforms in 2D and 3D) and an authored sample.gameScale:
## godot --headless -s tests/test_clip.gd (exits 1 on a failure).

const SheetPlayer = preload("res://addons/anvilfx/sheet_player.gd")
const SamplePlayer = preload("res://addons/anvilfx/sample_player.gd")
const LayerQuads = preload("res://addons/anvilfx/3d/layer_quads.gd")
const SHELL = "res://effects/anvilfx-starter/shell-impact"
const FRAME_MS = 1000.0 / 60.0   # shell-impact's sample fps
const NEAR = 0.0001

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_sheet_clip()
	_sample_clip()
	_game_scale()
	print("clip tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


## shell-impact's sample with `track_changes` laid over its "puff" track and `sample_changes` over the sample.
func _sample(track_changes: Dictionary = {}, sample_changes: Dictionary = {}) -> Node2D:
	var effect: Dictionary = SheetPlayer.load_effect(SHELL).duplicate(true)
	effect["sample"].merge(sample_changes, true)
	for track in effect["sample"]["tracks"]:
		if track["sheet"] == "puff":
			track.merge(track_changes, true)
	var sample := SamplePlayer.new()
	sample.setup(effect, SHELL)
	root.add_child(sample)
	sample.set_process(false)
	return sample


func _puff_node(sample: Node2D) -> Node2D:
	for pair in sample._tracks:
		if pair[0]["sheet"] == "puff":
			return pair[1]
	return null


## [enabled, min_u, max_u] the sprite's shader has, and what `left`..`right` cell shares are in its atlas UV.
func _clip_of(sprite: Sprite2D) -> Array:
	var material := sprite.material as ShaderMaterial
	return [material.get_shader_parameter("physical_clip_enabled"), material.get_shader_parameter("physical_min_u"),
			material.get_shader_parameter("physical_max_u")]


func _expected_u(sprite: Sprite2D, share: float) -> float:
	var width := float(sprite.texture.get_width())
	return sprite.region_rect.position.x / width + share * sprite.region_rect.size.x / width


# set_clip_x() cuts every layer to the cell shares given, follows the shown frame, and clear_clip_x() lifts it
func _sheet_clip() -> void:
	var sheet: Dictionary = SheetPlayer.load_effect(SHELL)["sheets"][0]
	var player := SheetPlayer.new()
	player.setup(sheet, SHELL)
	root.add_child(player)
	player.set_process(false)
	var sprite: Sprite2D = player._sprites[0]
	_check(_clip_of(sprite)[0] == false, "no cut until set_clip_x()")
	player.set_clip_x(0.25, 0.75)
	player.show_frame(3)
	var clip := _clip_of(sprite)
	_check(clip[0] == true and absf(clip[1] - _expected_u(sprite, 0.25)) < NEAR
			and absf(clip[2] - _expected_u(sprite, 0.75)) < NEAR, "the cut sits in the shown cell: %s" % [clip])
	player.clear_clip_x()
	_check(_clip_of(sprite)[0] == false, "clear_clip_x() lifts it")
	player.free()


# a sample track's clipX keys [[ms, left x, right x], ..] (sample px) become that sheet's cut, moving with time,
# and the 3D quads drawing it carry the same cut
func _sample_clip() -> void:
	# puff's cell is 160 px wide around x 120: x 80..160 is shares 0.25..0.75, x 100..180 is 0.375..0.875
	var sample := _sample({"clipX": [[0.0, 80.0, 160.0], [300.0, 120.0, 200.0]]})
	sample.seek_frame(0)
	var sprite: Sprite2D = _puff_node(sample)._sprites[0]
	var clip := _clip_of(sprite)
	_check(clip[0] == true and absf(clip[1] - _expected_u(sprite, 0.25)) < NEAR
			and absf(clip[2] - _expected_u(sprite, 0.75)) < NEAR, "clipX at its first key: %s" % [clip])
	sample.seek_frame(9)   # 150 ms, halfway between the keys
	clip = _clip_of(sprite)
	_check(clip[0] == true and absf(clip[1] - _expected_u(sprite, 0.375)) < NEAR
			and absf(clip[2] - _expected_u(sprite, 0.875)) < NEAR, "clipX between keys: %s" % [clip])

	var quads := LayerQuads.new()
	root.add_child(quads)
	quads.follow(sample)
	quads.sync(0.01, Color.WHITE, 1, Vector4.ZERO, 0.0)
	var matched := false
	for quad in quads.quads():
		var material := quad.material_override as ShaderMaterial
		if absf(float(material.get_shader_parameter("physical_min_u")) - clip[1]) < NEAR:
			matched = material.get_shader_parameter("physical_clip_enabled") == true \
					and absf(float(material.get_shader_parameter("physical_max_u")) - clip[2]) < NEAR
	_check(matched, "the 3D quad of a clipped layer carries the same cut")
	quads.free()

	var whole := _sample()
	whole.seek_frame(9)
	_check(_clip_of(_puff_node(whole)._sprites[0])[0] == false, "a track without clipX is not cut")
	sample.free()
	whole.free()


# sample.gameScale, when the pack wrote one, is the scale; without it the largest sheet's on-screen size sets it
func _game_scale() -> void:
	var guessed := _sample()
	_check(is_equal_approx(guessed.game_scale(), 64.0 / 160.0), "guessed from onScreenPx / track width (%s)" % guessed.game_scale())
	var authored := _sample({}, {"gameScale": 0.55})
	_check(is_equal_approx(authored.game_scale(), 0.55), "an authored gameScale wins (%s)" % authored.game_scale())
	var zero := _sample({}, {"gameScale": 0.0})
	_check(is_equal_approx(zero.game_scale(), 64.0 / 160.0), "gameScale 0 means guess")
	for each in [guessed, authored, zero]:
		each.free()
