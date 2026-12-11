extends SceneTree
## The game half of tests/test_live_link.gd, run by it under --remote-debug: a looping effect from one line and a
## shot every few frames from another, each reporting its node's speed and scale over the debugger
## ("anvilfx_test:shot" and "anvilfx_test:loop", [speed_scale, scale.x, modulate]) so the test sees what live tuning did.

const SHOT_EVERY = 6        # frames between shots
const LIFETIME_MS = 30000   # quit on its own if the test never stops it
const FPS = 60

var _loop: Node2D = null
var _frame := 0


func _initialize() -> void:
	Engine.max_fps = FPS
	var stage := Node2D.new()
	root.add_child(stage)
	current_scene = stage
	_start_loop.call_deferred()


func _start_loop() -> void:
	_loop = AnvilFX.spawn("shell-impact", Vector2(100, 100), {"loop": true})


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame % SHOT_EVERY == 0:
		_shoot()
		if is_instance_valid(_loop):
			EngineDebugger.send_message("anvilfx_test:loop", [_loop.speed_scale, _loop.scale.x, _loop.modulate])
	return Time.get_ticks_msec() > LIFETIME_MS


func _shoot() -> void:
	var shot := AnvilFX.spawn("shell-impact", Vector2(300, 200), {"speed": 1.0})
	EngineDebugger.send_message("anvilfx_test:shot", [shot.speed_scale, shot.scale.x, shot.modulate])
