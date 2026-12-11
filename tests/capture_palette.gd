extends SceneTree
## Renders the before and after of matching the starter effects to a game: a row of them as made, then a row per
## screenshot in that game's palette, each beside the screenshot and its swatches: capture/palette_match.png. Then
## the whole dock in the first screenshot's palette, its strip showing the swatches: capture/palette_dock.png.
## Needs a GPU (not --headless). Screenshots are given after `--`; with none, a made-up one is used:
## godot --path . -s tests/capture_palette.gd -- capture/shots/jungle.jpg capture/shots/space.jpg

const GamePalette = preload("res://addons/anvilfx/game_palette.gd")
const DockTheme = preload("res://addons/anvilfx/dock/dock_theme.gd")
const Look = preload("res://addons/anvilfx/dock/look.gd")
const Stage = preload("res://addons/anvilfx/dock/stage.gd")
const Dock = preload("res://addons/anvilfx/dock/dock.gd")
const DOCK_SIZE = Vector2i(1100, 600)
const DOCK_SETTLE_FRAMES = 30   # the grid lays out and every card's effect gets going
const STARTER = "res://effects/anvilfx-starter"
const CELL = Vector2(220, 170)
const SCALE = 2           # as on a Retina screen
const FRAME_TRIES = 24    # frames tried per effect to find its brightest, held in every row
const SETTLE_FRAMES = 8   # lets the stages lay out and draw the held frame
const SWATCH = 18
const ZOOM = 2.0          # the starters are drawn 64 px in game; this reads at a glance


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var effects := _starter_effects()
	var shots := _screenshots()
	var rows: Array[Image] = []
	GamePalette.store(PackedColorArray(), 0.0)
	var frames := []
	rows.append(await _row("As made", null, PackedColorArray(), effects, frames))
	for path in shots:
		var image := Image.load_from_file(path)
		var colours := GamePalette.extract(image)
		GamePalette.store(colours, GamePalette.DEFAULT_STRENGTH)
		rows.append(await _row("%s, %d%%" % [path.get_file().get_basename().capitalize(),
				roundi(GamePalette.DEFAULT_STRENGTH * 100.0)], image, colours, effects, frames))
	GamePalette.store(GamePalette.extract(Image.load_from_file(shots[0])), GamePalette.DEFAULT_STRENGTH)
	await _capture_dock()
	GamePalette.store(PackedColorArray(), 0.0)
	var sheet := Image.create(rows[0].get_width(), rows[0].get_height() * rows.size(), false, rows[0].get_format())
	for i in rows.size():
		sheet.blit_rect(rows[i], Rect2i(Vector2i.ZERO, rows[i].get_size()), Vector2i(0, i * rows[0].get_height()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://capture"))
	sheet.save_png("res://capture/palette_match.png")
	print("saved capture/palette_match.png")
	quit()


func _capture_dock() -> void:
	var view := SubViewport.new()
	view.size = DOCK_SIZE * SCALE
	view.size_2d_override = DOCK_SIZE
	view.size_2d_override_stretch = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var dock := Dock.new()
	dock.size = DOCK_SIZE
	view.add_child(dock)
	dock.reload()
	for i in DOCK_SETTLE_FRAMES:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://capture"))
	view.get_texture().get_image().save_png("res://capture/palette_dock.png")
	print("saved capture/palette_dock.png")
	view.queue_free()


func _screenshots() -> PackedStringArray:
	var given := PackedStringArray(OS.get_cmdline_user_args())
	if not given.is_empty():
		return given
	var made := Image.create(320, 200, false, Image.FORMAT_RGBA8)   # a forest game with a sand path
	made.fill(Color("2f4a2a"))
	made.fill_rect(Rect2i(0, 0, 320, 40), Color("8fc6e0"))
	made.fill_rect(Rect2i(0, 130, 320, 40), Color("d9c49c"))
	made.fill_rect(Rect2i(40, 80, 30, 20), Color("e0702a"))
	var path := "user://forest_game.png"
	made.save_png(path)
	return PackedStringArray([path])


func _starter_effects() -> PackedStringArray:
	var out := PackedStringArray()
	for folder in DirAccess.get_directories_at(STARTER):
		if FileAccess.file_exists(STARTER.path_join(folder).path_join("effect.json")):
			out.append(STARTER.path_join(folder).path_join("effect.json"))
	return out


## One row: the label, screenshot and swatches, then each effect held on a stage. Returns the rendered row.
## `frames`: the frame to hold per effect; empty, it is filled with each effect's brightest.
func _row(title: String, shot: Image, colours: PackedColorArray, effects: PackedStringArray, frames: Array) -> Image:
	var view := SubViewport.new()   # a window may be held to the screen's size; a viewport is not
	view.size = Vector2i(CELL * SCALE) * Vector2i(effects.size() + 1, 1)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var panel := PanelContainer.new()
	panel.theme = DockTheme.build(SCALE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line := HBoxContainer.new()
	line.add_child(_about(title, shot, colours))
	var stages: Array[Stage] = []
	for json in effects:
		var stage := Stage.new()
		stage.custom_minimum_size = CELL * SCALE
		stage.show_grid = false
		stage.floor_color = Look.SCREEN
		stage.zoom = ZOOM
		line.add_child(stage)
		stages.append(stage)
	panel.add_child(line)
	view.add_child(panel)
	await process_frame
	var finding := frames.is_empty()
	for i in stages.size():
		var effect: Node2D = stages[i].show_effect(effects[i])
		await process_frame
		if finding:
			frames.append(await _brightest(view, stages[i], effect))
		effect.seek_frame(frames[i])
	for i in SETTLE_FRAMES:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	await process_frame
	return image


## The frame of `effect` where its stage is brightest: the effect at its fullest.
func _brightest(view: SubViewport, stage: Control, effect: Node2D) -> int:
	var best := 0
	var best_light := -1.0
	var count: int = effect.frame_count()
	for k in FRAME_TRIES:
		var frame := k * count / FRAME_TRIES
		effect.seek_frame(frame)
		await RenderingServer.frame_post_draw
		var cell := view.get_texture().get_image().get_region(Rect2i(stage.get_global_rect()))
		cell.resize(32, 32, Image.INTERPOLATE_BILINEAR)
		var light := 0.0
		for y in 32:
			for x in 32:
				light += cell.get_pixel(x, y).get_luminance()
		if light > best_light:
			best_light = light
			best = frame
	return best


func _about(title: String, shot: Image, colours: PackedColorArray) -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size = CELL * SCALE
	var label := Label.new()
	label.text = title
	label.theme_type_variation = Look.TITLE
	box.add_child(label)
	if shot != null:
		var picture := TextureRect.new()
		picture.texture = ImageTexture.create_from_image(shot)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(picture)
	var swatches := HBoxContainer.new()
	for colour in colours:
		var swatch := ColorRect.new()
		swatch.color = colour
		swatch.custom_minimum_size = Vector2.ONE * SWATCH * SCALE
		swatches.add_child(swatch)
	box.add_child(swatches)
	return box
