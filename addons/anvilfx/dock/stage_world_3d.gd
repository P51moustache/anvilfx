@tool
extends Node3D
## The 3D floor of the dock's stage (stage.gd): a gridded ground in the pack's floor colour and a camera looking down
## at it the way the 3D starter scene's camera does (starters/three_d.tscn), so an AnvilFXEffect3D on the origin is
## previewed as it will look in a 3D game.

const FLOOR_SHADER = preload("../starters/floor_3d.gdshader")
const Look = preload("look.gd")
const FLOOR_SIZE = 400.0     # m: past the horizon at every zoom
const PITCH = -0.55          # rad, as the starter camera
const FOV = 50.0             # degrees, vertical
const FIT_SHARE = Vector2(0.9, 0.8)   # share of the stage a fitted effect fills, as the 2D stage
const DISTANCE_RANGE = Vector2(0.5, 200.0)   # m: keeps the camera off the floor and the ground in view
const EMPTY_DISTANCE = 8.0   # m: the starter camera's distance, for an effect with no size yet

var camera := Camera3D.new()
var _floor := MeshInstance3D.new()
var _material := ShaderMaterial.new()


func _init() -> void:
	camera.fov = FOV
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	add_child(camera)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * FLOOR_SIZE
	_material.shader = FLOOR_SHADER
	plane.material = _material
	_floor.mesh = plane
	add_child(_floor)
	paint(Look.GROUND, Look.GROUND)


## The ground and its grid lines (the same colour hides the grid).
func paint(ground: Color, line: Color) -> void:
	_material.set_shader_parameter("ground", ground)
	_material.set_shader_parameter("line", line)
	camera.environment.background_color = ground


## Aim the camera at `box` (an AnvilFXEffect3D's bounds() in m, on the origin, y down as the sheets are drawn) for a
## stage of `room` px. `px_per_px` > 0 draws each of the effect's in-game px that many screen px across (at
## `pixel_size` m per in-game px); 0 fits the box to the stage.
func frame(box: Rect2, room: Vector2, px_per_px: float, pixel_size: float) -> void:
	var basis := Basis.from_euler(Vector3(PITCH, 0.0, 0.0))
	var centre := basis.x * box.get_center().x - basis.y * box.get_center().y
	var distance := distance_for(box.size, room, px_per_px, pixel_size)
	camera.look_at_from_position(centre + basis * Vector3(0.0, 0.0, distance), centre)


## How far the camera stands so `size` (m) fits `room` (px), or so one in-game px is `px_per_px` screen px.
static func distance_for(size: Vector2, room: Vector2, px_per_px: float, pixel_size: float) -> float:
	if room.y <= 0.0:
		return DISTANCE_RANGE.y
	var half_view := tan(deg_to_rad(FOV) / 2.0)   # half the view's height per m of distance
	var distance: float
	if px_per_px > 0.0:
		distance = pixel_size * room.y / (2.0 * half_view * px_per_px)
	elif size.x > 0.0 and size.y > 0.0:
		var aspect := room.x / room.y
		var by_height := size.y / (FIT_SHARE.y * 2.0 * half_view)
		var by_width := size.x / (FIT_SHARE.x * 2.0 * half_view * aspect)
		distance = maxf(by_height, by_width)
	else:
		distance = EMPTY_DISTANCE
	return clampf(distance, DISTANCE_RANGE.x, DISTANCE_RANGE.y)
