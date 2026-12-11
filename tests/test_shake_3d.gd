extends SceneTree
## Headless checks for shaking a Camera3D (the shake spawn3d() uses):
## godot --headless -s tests/test_shake_3d.gd (exits 1 on a failure).

const Juice = preload("res://addons/anvilfx/juice.gd")
const SHAKE_FRAMES = 6     # frames to watch for the offset to move
const SHAKE_SECONDS = 0.2
const SETTLE_MSEC = 600    # real time well past SHAKE_SECONDS (the shake runs on real time)

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_offsets()
	await _shake_camera_3d()
	print("shake 3D tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


# a Camera3D's shake offset is its (h_offset, v_offset); a Camera2D's is its offset
func _offsets() -> void:
	var camera_3d := Camera3D.new()
	Juice.set_offset(camera_3d, Vector2(0.5, -0.25))
	_check(camera_3d.h_offset == 0.5 and camera_3d.v_offset == -0.25, "set_offset moves h_offset and v_offset")
	_check(Juice.offset_of(camera_3d) == Vector2(0.5, -0.25), "offset_of reads them back")
	camera_3d.free()
	var camera_2d := Camera2D.new()
	Juice.set_offset(camera_2d, Vector2(3, 4))
	_check(camera_2d.offset == Vector2(3, 4) and Juice.offset_of(camera_2d) == Vector2(3, 4), "Camera2D keeps offset")
	camera_2d.free()


func _shake_camera_3d() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	current_scene = stage
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.current = true
	camera.h_offset = 0.1   # the shake must put back the camera's own offset, not zero
	AnvilFX.shake(0.5, SHAKE_SECONDS, camera)
	var moved := false
	for i in SHAKE_FRAMES:
		await process_frame
		moved = moved or not is_equal_approx(camera.h_offset, 0.1) or camera.v_offset != 0.0
	_check(moved, "shake moves the Camera3D's offset")
	_check(absf(camera.h_offset - 0.1) <= 0.5 and absf(camera.v_offset) <= 0.5, "within the strength in metres")
	var until := Time.get_ticks_msec() + SETTLE_MSEC
	while Time.get_ticks_msec() < until:
		await process_frame
	await process_frame
	_check(is_equal_approx(camera.h_offset, 0.1) and camera.v_offset == 0.0, "shake puts the Camera3D's offset back")
	_check(camera.position == Vector3.ZERO, "shake never moves the camera itself")
	stage.queue_free()
