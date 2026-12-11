extends SceneTree
## Headless checks for hit-stop and camera shake (juice.gd): its pure maths, then the node on real cameras.
## godot --headless -s tests/test_juice.gd (exits 1 on a failure).

const Juice = preload("res://addons/anvilfx/juice.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _real_seconds(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func _run() -> void:
	_maths()
	_offsets()
	await _hit_stop()
	await _shake()
	print("juice tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _maths() -> void:
	_check(Juice.stop_end(0, 1000, 0.5) == 501000, "a hit-stop ends `seconds` after now")
	_check(Juice.stop_end(900000, 1000, 0.5) == 900000, "a shorter second hit keeps the later end")
	_check(Juice.stop_end(200000, 1000, 0.5) == 501000, "a longer second hit extends it")

	_check(Juice.current_strength(8.0, 1.0, 1.0) == 8.0, "full strength at the start")
	_check(Juice.current_strength(8.0, 0.5, 1.0) == 2.0, "fades with the square of the time left")
	_check(Juice.current_strength(8.0, 0.0, 1.0) == 0.0 and Juice.current_strength(8.0, 0.5, 0.0) == 0.0, "nothing when over")
	_check(Juice.current_strength(8.0, 3.0, 1.0) == 8.0, "never more than the strength")

	var start := Juice.shake_offset(10.0, 1.0, 1.0, 0.0)
	_check(start.is_equal_approx(Vector2(0.0, cos(0.6)) * 10.0), "offset at t=0 (%s)" % start)
	var most := 0.0
	var samples: Array[Vector2] = []
	for i in 40:
		var offset := Juice.shake_offset(10.0, 1.0, 1.0, i * 0.007)
		most = maxf(most, offset.length())
		samples.append(offset)
	_check(most <= 10.0 * sqrt(2.0) + 0.001, "offset stays within reach on each axis")
	_check(absf(samples[3].cross(samples[7])) > 1.0, "the two axes wobble out of step, not along one line")
	_check(Juice.shake_offset(10.0, 0.0, 1.0, 0.3) == Vector2.ZERO, "no offset once over")


func _offsets() -> void:
	var cam2 := Camera2D.new()
	Juice.set_offset(cam2, Vector2(3, 4))
	_check(cam2.offset == Vector2(3, 4) and Juice.offset_of(cam2) == Vector2(3, 4), "a Camera2D's offset")
	var cam3 := Camera3D.new()
	Juice.set_offset(cam3, Vector2(0.5, -0.25))
	_check(cam3.h_offset == 0.5 and cam3.v_offset == -0.25 and Juice.offset_of(cam3) == Vector2(0.5, -0.25),
			"a Camera3D's h_offset and v_offset")
	cam2.free()
	cam3.free()


func _hit_stop() -> void:
	var juice := Juice.of(self)
	await _frames(1)
	_check(juice.is_inside_tree() and Juice.of(self) == juice, "one juice node under the root")
	juice.hit_stop(0.0)
	_check(not juice.is_stopping() and Engine.time_scale == 1.0, "a zero hit-stop does nothing")
	juice.hit_stop(0.1, 0.2)
	_check(juice.is_stopping() and Engine.time_scale == 0.2, "hit_stop slows time")
	juice.hit_stop(0.3)
	_check(Engine.time_scale == Juice.DEFAULT_STOP_SCALE, "a second hit takes its own time scale")
	await _real_seconds(0.2)
	_check(juice.is_stopping(), "a second, longer hit extends the stop")
	await _real_seconds(0.25)
	_check(not juice.is_stopping() and Engine.time_scale == 1.0, "time scale is put back (%f)" % Engine.time_scale)

	Engine.time_scale = 0.5   # a slow-motion moment the game set
	juice.hit_stop(0.05)
	await _real_seconds(0.15)
	_check(Engine.time_scale == 0.5, "the game's own time scale comes back, not 1")
	juice.hit_stop(5.0)
	root.remove_child(juice)
	_check(Engine.time_scale == 0.5 and not juice.is_stopping(), "leaving the tree ends a hit-stop")
	root.add_child(juice)
	Engine.time_scale = 1.0


func _shake() -> void:
	var juice := Juice.of(self)
	var stage := Node2D.new()
	root.add_child(stage)
	var camera := Camera2D.new()
	stage.add_child(camera)
	camera.offset = Vector2(7, 0)
	juice.shake(0.0, 0.3, camera)
	juice.shake(5.0, 0.0, camera)
	await _frames(3)
	_check(camera.offset == Vector2(7, 0), "a zero strength or length does nothing")

	juice.shake(10.0, 0.3, camera)
	juice.shake(2.0, 0.3, camera)
	_check(juice._shake_strength == 10.0, "a weaker shake during a stronger one is ignored")
	juice.shake(20.0, 0.3, camera)
	_check(juice._shake_strength == 20.0, "a stronger one takes over")
	await _frames(3)
	_check(camera.offset != Vector2(7, 0), "the camera's offset moves")
	_check((camera.offset - Vector2(7, 0)).length() <= 20.0 * sqrt(2.0), "within the strength")
	_check(camera.position == Vector2.ZERO, "its position never moves")
	await _real_seconds(0.4)
	_check(camera.offset == Vector2(7, 0), "the offset is put back as it was (%s)" % camera.offset)

	var cam3 := Camera3D.new()
	stage.add_child(cam3)
	juice.shake(0.5, 0.3, cam3)
	await _frames(3)
	_check(cam3.h_offset != 0.0 or cam3.v_offset != 0.0, "a Camera3D shakes by its h and v offset")
	await _real_seconds(0.4)
	_check(cam3.h_offset == 0.0 and cam3.v_offset == 0.0, "the Camera3D is put back")
	stage.queue_free()
