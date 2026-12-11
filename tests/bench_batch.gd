extends SceneTree
## How many effects can play at once at 60 fps: pooled nodes (AnvilFX.spawn with "pool") against one batch
## (AnvilFX.batch). Each step holds N copies of shell-impact on screen by spawning N / lifetime a second, doubling N
## until a frame takes longer than a 60 fps frame. Prints a table and the most each way kept at 60 fps.
##   CPU only:  godot --headless --path . -s tests/bench_batch.gd
##   With the graphics card (the real frame rate): godot --path . -s tests/bench_batch.gd
## Optional user args after "--": max=<N> to stop sooner, modes=pool,batch.

const EFFECT = "shell-impact"
const START = 250                 # copies on screen in the first step
const MAX_ALIVE = 64000
const SETTLE_FRAMES = 30          # let the count reach N before measuring
const MEASURE_FRAMES = 90
const BUDGET_MS = 1000.0 / 60.0   # a 60 fps frame
const GIVE_UP_MS = 3.0 * BUDGET_MS   # past this a mode is far over; bigger steps would only take long
const VIEW = Vector2(1280, 720)

var _stage: Node2D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(VIEW)
	var args := _args()
	var modes: PackedStringArray = String(args.get("modes", "pool,batch")).split(",")
	var top := int(args.get("max", MAX_ALIVE))
	print("renderer: %s, %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()])
	print("%-6s %7s %9s %9s %9s" % ["mode", "alive", "mean ms", "p95 ms", "worst ms"])
	var best := {}
	for mode in modes:
		var alive := START
		best[mode] = 0
		while alive <= top:
			var row := await _step(mode, alive)
			print("%-6s %7d %9.2f %9.2f %9.2f" % [mode, alive, row[0], row[1], row[2]])
			if row[1] <= BUDGET_MS:
				best[mode] = alive
			if row[0] > GIVE_UP_MS:
				break
			alive *= 2
	for mode in best:
		print("%s: %d effects on screen at 60 fps (p95 frame under %.1f ms)" % [mode, best[mode], BUDGET_MS])
	if best.has("pool") and best.has("batch") and best["pool"] > 0:
		print("batch / pool: %.1fx" % (float(best["batch"]) / best["pool"]))
	quit()


## Hold `alive` copies of the effect for a while; returns [mean, p95, worst] frame ms.
func _step(mode: String, alive: int) -> Array:
	_stage = Node2D.new()
	root.add_child(_stage)
	current_scene = _stage
	var batch: AnvilFXBatch = AnvilFX.batch(EFFECT, {"capacity": alive + alive / 4}) if mode == "batch" else null
	if mode == "pool":
		AnvilFX.warm([EFFECT], alive)
	var life_ms := batch.life_ms() if batch else 300.0
	var owed := 0.0
	var times := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	for frame in SETTLE_FRAMES + MEASURE_FRAMES:
		owed += alive * (1000.0 / 60.0) / life_ms   # a steady 60 fps feed, so N stay on screen
		while owed >= 1.0:
			owed -= 1.0
			var at := Vector2(randf() * VIEW.x, randf() * VIEW.y)
			if batch:
				batch.spawn(at, {"rotation": randf() * TAU})
			else:
				AnvilFX.spawn(EFFECT, at, {"pool": true, "rotation": randf() * TAU})
		await process_frame
		var now := Time.get_ticks_usec()
		if frame >= SETTLE_FRAMES:
			times.append((now - last) / 1000.0)
		last = now
	_stage.queue_free()
	for i in 30:   # let pooled copies end and go back before the next step
		await process_frame
	times.sort()
	var mean := 0.0
	for t in times:
		mean += t
	return [mean / times.size(), times[int(times.size() * 0.95)], times[times.size() - 1]]


func _args() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		if "=" in arg:
			out[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	return out
