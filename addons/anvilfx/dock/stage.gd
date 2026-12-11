@tool
extends SubViewportContainer
## A little floor with one AnvilFXEffect on it, drawn in its own viewport so the effect's blends land on the
## floor colour, as in a game. The cards and the preview pane both use it.
##
## zoom 0 fits the effect to the stage (cards); a positive zoom draws it at that multiple of its game size.
## three_d shows it as an AnvilFXEffect3D billboard on a 3D floor instead (stage_world_3d.gd), as a 3D game will;
## both effect nodes play, pause and seek alike, so the player controls work on either.

const Effect = preload("../effect.gd")
const Effect3D = preload("../effect_3d.gd")
const StageWorld3D = preload("stage_world_3d.gd")
const Look = preload("look.gd")
const GRID_STEP = 32.0   # floor grid spacing in px, as the sample project's floor
const FIT_MAX = 4.0      # cards may enlarge a small effect this much so it reads at card size

var effect: Node = null   # an Effect, or an Effect3D when three_d
var floor_color := Look.GROUND:
	set(value):
		floor_color = value
		_floor.queue_redraw()
		_paint_world()
var zoom: float = 0.0:
	set(value):
		zoom = value
		_place()
var show_grid := true:
	set(value):
		show_grid = value
		_floor.queue_redraw()
		_paint_world()
## Show the effect in the game's palette (game_palette.gd); off shows it as made, for the before and after view.
var recoloured := true:
	set(value):
		recoloured = value
		if effect:
			effect.match_game_colours = value
## Show effects in 3D. Takes effect from the next show_effect().
var three_d := false:
	set(value):
		three_d = value
		_viewport.disable_3d = not value
		_floor.visible = not value
		_world.visible = value

var _viewport := SubViewport.new()
var _floor := _Floor.new()
var _world := StageWorld3D.new()


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_viewport.audio_listener_enable_2d = false
	_viewport.own_world_3d = true   # the 3D floor never joins the editor's own 3D world
	_floor.stage = self
	_viewport.add_child(_floor)
	_world.visible = false
	_paint_world()   # the grid shows on the 3D floor before any floor_color is set
	_viewport.add_child(_world)
	add_child(_viewport)
	resized.connect(_place)


## Show `json_path` (an effect.json), `sheet` of it ("" the whole effect). Returns the effect node (an Effect3D when
## three_d).
func show_effect(json_path: String, sheet: String = "", editor_replay: bool = true) -> Node:
	if effect:
		effect.queue_free()
	effect = Effect3D.new() if three_d else Effect.new()
	effect.editor_replay = editor_replay
	effect.match_game_colours = recoloured
	effect.effect = load(json_path)
	effect.sheet = sheet
	(_world if three_d else _viewport).add_child(effect)
	_place()
	return effect


func clear() -> void:
	if effect:
		effect.queue_free()
		effect = null


func _place() -> void:
	if effect == null or not effect.is_inside_tree():
		return
	var room := size
	var box: Rect2 = effect.bounds()
	if effect is Effect3D:
		_world.frame(box, room, zoom, effect.pixel_size)
		return
	var k := zoom
	if zoom <= 0.0:
		k = 1.0
		if box.size.x > 0.0 and box.size.y > 0.0:
			k = minf(FIT_MAX, minf(room.x * 0.9 / box.size.x, room.y * 0.8 / box.size.y))
	effect.scale = Vector2.ONE * k
	effect.position = (room / 2.0 - box.get_center() * k).round()
	_floor.queue_redraw()


func _paint_world() -> void:
	_world.paint(floor_color, grid_line(floor_color) if show_grid else floor_color)


## The grid's line colour on a floor of `ground`: a shade lighter on a dark floor, darker on a light one.
static func grid_line(ground: Color) -> Color:
	return ground.lightened(0.09) if ground.get_luminance() < 0.5 else ground.darkened(0.08)


class _Floor extends Node2D:
	var stage

	func _draw() -> void:
		var area: Vector2 = stage.size
		draw_rect(Rect2(Vector2.ZERO, area), stage.floor_color)
		if not stage.show_grid:
			return
		var line: Color = stage.grid_line(stage.floor_color)
		var x := fposmod(area.x / 2.0, GRID_STEP)
		while x < area.x:
			draw_line(Vector2(x, 0), Vector2(x, area.y), line)
			x += GRID_STEP
		var y := fposmod(area.y / 2.0, GRID_STEP)
		while y < area.y:
			draw_line(Vector2(0, y), Vector2(area.x, y), line)
			y += GRID_STEP
