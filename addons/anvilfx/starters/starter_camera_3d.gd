extends Camera3D
## The 3D starter scene's camera: it circles `target`. When the scene runs, the mouse wheel zooms, a right- or
## middle-drag turns around the target and the arrow keys turn too. Keep it, or replace it with your game's camera.

const ZOOM_STEP = 1.15
const DISTANCE_RANGE = Vector2(3.0, 40.0)   # m
const PITCH_RANGE = Vector2(-1.45, -0.15)   # rad: from nearly straight down to a low view over the floor
const DRAG_TURN = 0.006                     # rad per px dragged
const KEY_TURN = 1.6                        # rad per second for the arrow keys

@export var target := Vector3.ZERO
@export var distance := 8.0
@export var yaw := 0.0
@export var pitch := -0.55


func _ready() -> void:
	_place()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.0 / ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(ZOOM_STEP)
	elif event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT):
		_turn(-event.relative.x * DRAG_TURN, -event.relative.y * DRAG_TURN)


func _process(delta: float) -> void:
	var keys := Input.get_vector("ui_left", "ui_right", "ui_down", "ui_up")
	if keys != Vector2.ZERO:
		_turn(-keys.x * KEY_TURN * delta, keys.y * KEY_TURN * delta)


func _turn(by_yaw: float, by_pitch: float) -> void:
	yaw += by_yaw
	pitch = clampf(pitch + by_pitch, PITCH_RANGE.x, PITCH_RANGE.y)
	_place()


func _zoom_by(factor: float) -> void:
	distance = clampf(distance * factor, DISTANCE_RANGE.x, DISTANCE_RANGE.y)
	_place()


func _place() -> void:
	var offset := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3(0.0, 0.0, distance)
	look_at_from_position(target + offset, target)
