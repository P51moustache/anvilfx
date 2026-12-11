extends SceneTree
## Headless checks for matching effects to a game's palette: godot --headless -s tests/test_game_palette.gd (exits 1
## on a failure). A screenshot's main colours, the shader uniforms made from them, the setting every effect reads,
## the light layers (never the holdouts) taking it, 2D and 3D, live, and the dock's screenshot and before/after view.

const GamePalette = preload("res://addons/anvilfx/game_palette.gd")
const SheetPlayer = preload("res://addons/anvilfx/sheet_player.gd")
const Dock = preload("res://addons/anvilfx/dock/dock.gd")
const SHELL = "res://effects/anvilfx-starter/shell-impact/effect.json"
const FOREST = Color("2f4a2a")   # the game's ground
const SAND = Color("d9c49c")
const EMBER = Color("c0392b")
const SKY = Color("3a6ea5")
const NEAR = 0.03                # OKLab distance that reads as the same colour
const SCREENSHOT = "user://test_game_palette_screenshot.png"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_check_oklab()
	_check_extract()
	_check_uniforms()
	_check_setting()
	_check_sheet_layers()
	await _check_effect()
	await _check_effect_3d()
	await _check_dock()
	GamePalette.store(PackedColorArray(), 0.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCREENSHOT))
	print("game palette tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


## A made-up game screenshot: mostly forest floor, a sand path, a few red embers and a strip of sky.
func _screenshot() -> Image:
	var image := Image.create(200, 100, false, Image.FORMAT_RGBA8)
	image.fill(FOREST)
	image.fill_rect(Rect2i(0, 0, 200, 10), SKY)         # 10%
	image.fill_rect(Rect2i(0, 60, 200, 25), SAND)       # 25%
	image.fill_rect(Rect2i(20, 30, 30, 20), EMBER)      # 3%
	return image


func _same(a: Color, b: Color) -> bool:
	return GamePalette.to_oklab(a).distance_to(GamePalette.to_oklab(b)) < NEAR


func _check_oklab() -> void:
	for colour in [FOREST, SAND, EMBER, SKY, Color.WHITE, Color.BLACK]:
		var back := GamePalette.from_oklab(GamePalette.to_oklab(colour))
		_check(back.is_equal_approx(colour) or Vector3(back.r - colour.r, back.g - colour.g, back.b - colour.b).length() < 0.002,
				"OKLab there and back keeps %s" % colour.to_html(false))
	_check(absf(GamePalette.to_oklab(Color.WHITE).x - 1.0) < 0.001, "white has lightness 1")


func _check_extract() -> void:
	var colours := GamePalette.extract(_screenshot())
	_check(colours.size() == 4, "a four-colour screenshot gives four colours (got %d)" % colours.size())
	if colours.size() == 4:
		_check(_same(colours[0], FOREST) and _same(colours[1], SAND) and _same(colours[2], SKY) and _same(colours[3], EMBER),
				"the colours come most of the picture first: %s" % [colours])
	var flat := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	flat.fill(SAND)
	_check(GamePalette.extract(flat).size() == 1, "a one-colour picture gives one colour")
	_check(GamePalette.extract(_screenshot(), 2, 0).size() == 2, "the count caps the main colours")
	var accents := GamePalette.extract(_screenshot(), 2, 2)
	_check(accents.size() == 4 and _same(accents[2], EMBER) and _same(accents[3], SKY),
			"then the most vivid small colours follow, most vivid first: %s" % [accents])
	var spark := _screenshot()
	spark.fill_rect(Rect2i(100, 40, 8, 8), Color("ffd400"))   # 0.3% of the picture: a button, a team colour
	_check(Array(GamePalette.extract(spark)).any(func(c: Color) -> bool: return _same(c, Color("ffd400"))),
			"a vivid accent too small to be a main colour is kept")
	_check(GamePalette.extract_file("res://no-such-shot.png").is_empty(), "a missing file gives no colours")
	_check(GamePalette.extract_file("res://effects/anvilfx-starter/shell-impact/effect.json").is_empty(),
			"a file that is not a picture gives no colours")


func _check_uniforms() -> void:
	var made := GamePalette.uniforms(PackedColorArray([Color("808080"), EMBER, FOREST]))
	_check(made.size() == 2, "a grey has no hue and is left out")
	for each in made:
		_check(absf(Vector2(each.x, each.y).length() - 1.0) < 0.001, "a hue is a unit direction")
		_check(each.z >= GamePalette.MIN_CHROMA_KEEP and each.z <= 1.0, "the saturation kept stays in range")
	_check(made[0].z > made[1].z, "a vivid ember keeps more saturation than a muted forest")
	_check(GamePalette.uniforms(PackedColorArray([Color.WHITE, Color.BLACK])).is_empty(), "a grey game has no hues")


func _check_setting() -> void:
	GamePalette.store(PackedColorArray(), 0.0)
	_check(GamePalette.colours().is_empty() and GamePalette.look(true)[1] == 0.0, "no palette: effects play as made")
	GamePalette.store(PackedColorArray([EMBER, SKY]), 0.6)
	_check(GamePalette.colours().size() == 2 and is_equal_approx(GamePalette.strength(), 0.6), "a stored palette reads back")
	_check(GamePalette.look(true)[0].size() == 2 and is_equal_approx(GamePalette.look(true)[1], 0.6), "an effect takes it")
	_check(GamePalette.look(false)[1] == 0.0, "an effect that opts out plays as made")
	_check(ProjectSettings.has_setting(GamePalette.COLOURS_SETTING), "it lives in Project Settings, which export with the game")
	GamePalette.store(PackedColorArray(), 0.6)
	_check(not ProjectSettings.has_setting(GamePalette.COLOURS_SETTING), "clearing removes the setting")


## shell-impact's scuff has a multiply holdout and an additive light.
func _check_sheet_layers() -> void:
	var data := SheetPlayer.load_effect(SHELL.get_base_dir())
	var player := SheetPlayer.new()
	player.setup(data["sheets"][1], SHELL.get_base_dir())
	var look := [GamePalette.uniforms(PackedColorArray([EMBER])), 0.8]
	player.set_palette(look[0], look[1])
	var holdout := player._sprites[0].material as ShaderMaterial
	var light := player._sprites[1].material as ShaderMaterial
	_check(is_equal_approx(float(light.get_shader_parameter("recolour")), 0.8), "the light layer takes the palette")
	_check(int(light.get_shader_parameter("palette_size")) == 1, "with its one hue")
	_check(holdout.get_shader_parameter("recolour") == null, "the holdout never does: it would colour the ground")
	player.free()


func _recolour_of(effect: Node2D) -> float:
	for player in effect.find_children("*", "Node2D", true, false):
		for sprite in player.get_children():
			if sprite is Sprite2D and (sprite.material as ShaderMaterial).get_shader_parameter("recolour") != null:
				return float((sprite.material as ShaderMaterial).get_shader_parameter("recolour"))
	return -1.0


func _check_effect() -> void:
	GamePalette.store(PackedColorArray([EMBER]), 0.7)
	var effect := AnvilFXEffect.new()
	effect.effect = load(SHELL)
	root.add_child(effect)
	await process_frame
	_check(is_equal_approx(_recolour_of(effect), 0.7), "a whole effect plays in the game's palette")
	GamePalette.store(PackedColorArray([EMBER]), 0.3)
	await process_frame
	_check(is_equal_approx(_recolour_of(effect), 0.3), "a palette changed while it plays shows at once")
	effect.match_game_colours = false
	_check(_recolour_of(effect) == 0.0, "match_game_colours off plays it as made")
	effect.match_game_colours = true
	var pieces := effect.unpack_pieces()
	await process_frame
	_check(pieces.size() == 2 and pieces.all(func(piece) -> bool: return is_equal_approx(_recolour_of(piece), 0.3)),
			"unpacked pieces keep the palette")
	effect.queue_free()


func _check_effect_3d() -> void:
	GamePalette.store(PackedColorArray([SKY]), 0.5)
	var effect := AnvilFXEffect3D.new()
	effect.effect = load(SHELL)
	root.add_child(effect)
	await process_frame
	await process_frame
	var recoloured := effect.layer_quads().filter(func(quad: MeshInstance3D) -> bool:
		return (quad.material_override as ShaderMaterial).get_shader_parameter("recolour") != null)
	_check(effect.layer_quads().size() == 3 and recoloured.size() == 2, "the 3D light quads take the palette, the holdout not")
	_check(recoloured.all(func(quad: MeshInstance3D) -> bool:
		return is_equal_approx(float((quad.material_override as ShaderMaterial).get_shader_parameter("recolour")), 0.5)),
			"at the palette's strength")
	effect.match_game_colours = false
	await process_frame
	_check(recoloured.all(func(quad: MeshInstance3D) -> bool:
		return float((quad.material_override as ShaderMaterial).get_shader_parameter("recolour")) == 0.0),
			"and play as made when it opts out")
	effect.queue_free()


func _check_dock() -> void:
	GamePalette.store(PackedColorArray(), 0.0)
	_screenshot().save_png(SCREENSHOT)
	var saves := [0]
	var dock := Dock.new()
	dock.size = Vector2(1100, 600)
	dock.save_settings = func() -> void: saves[0] += 1
	root.add_child(dock)
	dock.reload()
	await process_frame
	_check(dock._palette._invite.visible and not dock._palette._matched.visible, "with no palette the strip invites a screenshot")
	_check(dock._can_drop_data(Vector2.ZERO, {"type": "files", "files": [SCREENSHOT]}), "a screenshot can be dropped on the dock")
	_check(not dock.match_screenshot("res://no-such-shot.png"), "a missing screenshot changes nothing")
	_check(dock.match_screenshot(SCREENSHOT), "a screenshot is matched")
	_check(GamePalette.colours().size() == 4 and is_equal_approx(GamePalette.strength(), GamePalette.DEFAULT_STRENGTH),
			"its colours become the game palette at the default strength")
	_check(saves[0] == 1, "and the plugin is asked to keep it")
	_check(dock._palette._matched.visible and dock._palette._swatches.get_child_count() == 4, "the strip shows the swatches")
	await process_frame
	var stage_effect: Node2D = dock._preview._stage.effect
	_check(stage_effect != null and _recolour_of(stage_effect) > 0.0, "the preview plays in the game's colours")
	dock._palette._strength.value = 0.4
	await process_frame
	_check(is_equal_approx(GamePalette.strength(), 0.4) and is_equal_approx(_recolour_of(stage_effect), 0.4),
			"the strength slider shows live")
	dock._palette._before.button_pressed = true
	var cards: Array = dock._grid._cards.values()
	_check(_recolour_of(dock._preview._stage.effect) == 0.0, "Before shows the preview as made")
	_check(cards.all(func(card) -> bool: return _recolour_of(card._stage.effect) == 0.0), "and every card")
	dock._palette._before.button_pressed = false
	_check(cards.all(func(card) -> bool: return is_equal_approx(_recolour_of(card._stage.effect), 0.4)),
			"after: every card in the game's colours")
	dock._palette.clear_pressed.emit()
	_check(GamePalette.colours().is_empty() and dock._palette._invite.visible, "Clear goes back to the effects as made")
	dock.queue_free()
	await process_frame
