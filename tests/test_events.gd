extends SceneTree
## Headless checks for effect events (named frames such as "impact"): godot --headless -s tests/test_events.gd
## (exits 1 on a failure). Players are stepped by hand with a fixed frame time, so each check knows the frame.

const FrameEvents = preload("res://addons/anvilfx/frame_events.gd")
const SheetPlayer = preload("res://addons/anvilfx/sheet_player.gd")
const SamplePlayer = preload("res://addons/anvilfx/sample_player.gd")
const SpawnCode = preload("res://addons/anvilfx/dock/spawn_code.gd")
const EventMarks = preload("res://addons/anvilfx/dock/event_marks.gd")
const Pool = preload("res://addons/anvilfx/effect_pool.gd")
const SHELL = "res://effects/anvilfx-starter/shell-impact"
const STEP = 1.0 / 240.0   # s per hand-stepped frame: four ticks per 60 fps sheet frame
const IMPACT_FRAME = 3      # shell-impact's puff names frame 3 "impact" (its brightest), 50 ms in at 60 fps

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


func _run() -> void:
	_frame_events()
	_sheet_player()
	_sample_player()
	_dock()
	await _spawned()
	print("event tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _frame_events() -> void:
	var sheet := {"name": "s", "frames": 8, "events": [{"name": "hit", "frame": 2}, {"name": "off", "frame": 9},
			{"name": "", "frame": 1}, {"name": "tail", "frame": 7}]}
	_check(FrameEvents.read(sheet).size() == 2, "events off the sheet or without a name are dropped")
	var ev = FrameEvents.new(sheet)
	ev.hold(-1)
	_check(ev.advance(1, 0, 8, false).is_empty(), "nothing before the event's frame")
	_check(ev.advance(5, 0, 8, false) == PackedStringArray(["hit"]), "a frame jumped over still fires")
	_check(ev.advance(3, 0, 8, false).is_empty() and ev.advance(5, 0, 8, false).is_empty(), "going back doesn't refire")
	_check(ev.advance(40, 0, 8, false) == PackedStringArray(["tail"]), "a one-shot's end fires its last frames once")
	ev.hold(-1)
	_check(ev.advance(2, 3, 5, false).is_empty(), "a trimmed-away frame never fires")
	ev.hold(-1)
	_check(ev.advance(7, 0, 8, true) == PackedStringArray(["hit", "tail"]), "a loop's first cycle fires")
	_check(ev.advance(15, 0, 8, true) == PackedStringArray(["hit", "tail"]), "a loop fires every cycle")
	_check(ev.advance(100, 0, 8, true).size() == 2, "a long jump in a loop fires one cycle at most")


## Steps `player` until it stops, returning [event name, frame showing] pairs.
func _play_through(player, ticks: int = 400) -> Array:
	var heard := []
	player.event.connect(func(name: String) -> void: heard.append([name, player.current_frame()]))
	player.play()
	for i in ticks:
		if not player.playing:
			break
		player._process(STEP)
	return heard


func _puff() -> Node2D:
	var sheets: Array = SheetPlayer.load_effect(SHELL)["sheets"]
	var player := SheetPlayer.new()
	player.setup(sheets.filter(func(s): return s["name"] == "puff")[0], SHELL)
	root.add_child(player)
	player.set_process(false)   # stepped by hand
	return player


func _sheet_player() -> void:
	var player := _puff()
	var heard := _play_through(player)
	_check(heard.size() == 1 and heard[0][0] == "impact", "the impact fires once: %s" % [heard])
	_check(player.event_frames() == [{"name": "impact", "frame": IMPACT_FRAME}], "event_frames lists the impact")

	player = _puff()
	player.speed_scale = 10.0   # 2.5 sheet frames a tick (frames 2, then 5): frame 3 is jumped over
	heard = _play_through(player)
	_check(heard.size() == 1, "fast playback still fires it once: %s" % [heard])

	player = _puff()
	player.trim_start_ms = 100.0   # starts on frame 6, after the impact
	_check(_play_through(player).is_empty() and player.event_frames().is_empty(), "trim_start past it: no impact")

	player = _puff()
	player.trim_end_ms = 250.0   # keeps frames 0 to 2
	_check(_play_through(player).is_empty(), "trim_end before it: no impact")

	player = _puff()
	player.trim_start_ms = 2.0 * 1000.0 / 60.0   # starts on frame 2: the impact is the pass's second frame
	_check(player.event_frames() == [{"name": "impact", "frame": IMPACT_FRAME - 2}], "trim renumbers the marker")
	_check(_play_through(player).size() == 1, "trim before it still fires")

	player = _puff()
	player.delay_ms = 100.0
	var ticks_before := [0]
	var count := [0]
	player.event.connect(func(_n): ticks_before[0] = count[0])
	player.play()
	while player.playing and count[0] < 400:
		player._process(STEP)
		count[0] += 1
	_check(ticks_before[0] >= int((0.1 + IMPACT_FRAME / 60.0) / STEP) - 1, "a delay holds the impact back")

	player = _puff()
	player.seek_frame(5)
	heard = []
	player.event.connect(func(n): heard.append(n))
	player.resume()
	for i in 200:
		player._process(STEP)
	_check(heard.is_empty(), "resuming after a seek past it doesn't fire it")
	heard.clear()
	player.play()
	for i in 200:
		player._process(STEP)
	_check(heard.size() == 1, "play() starts the events over")

	player = _puff()
	player.looping = true
	heard = []
	player.event.connect(func(n): heard.append(n))
	player.play()
	for i in int(3 * 0.3 / STEP) + 2:   # three 300 ms cycles
		player._process(STEP)
	_check(heard.size() == 3, "a looping sheet fires each cycle: %d" % heard.size())
	for node in root.get_children():
		if node is SheetPlayer:
			node.free()


func _sample_player() -> void:
	var sample := SamplePlayer.new()
	sample.setup(SheetPlayer.load_effect(SHELL), SHELL)
	root.add_child(sample)
	sample.set_process(false)
	_check(sample.event_frames() == [{"name": "impact", "frame": IMPACT_FRAME}], "the whole effect marks the impact")
	var heard := _play_through(sample)
	_check(heard.size() == 1 and heard[0][1] == IMPACT_FRAME, "the whole effect fires it on its frame: %s" % [heard])

	sample.pieces = {"puff": {"delay_ms": 50.0}}
	_check(sample.event_frames() == [{"name": "impact", "frame": IMPACT_FRAME + 3}], "a piece delay moves the marker")
	heard = _play_through(sample)
	_check(heard.size() == 1 and heard[0][1] == IMPACT_FRAME + 3, "a piece delay moves the event: %s" % [heard])

	sample.pieces = {"puff": {"enabled": false}}
	_check(sample.event_frames().is_empty(), "a hidden piece has no marker")
	heard = _play_through(sample)
	_check(heard.is_empty(), "a hidden piece fires nothing")
	sample.free()


func _dock() -> void:
	var entry := {"id": "shell-impact", "title": "Shell impact", "sheet_scenes": {}, "sheets": ["puff", "scuff"]}
	var plain := SpawnCode.spawn_code(entry, "")
	_check(not "juice_on" in plain, "no event hint for an effect without events")
	var hinted := SpawnCode.spawn_code(entry, "", 1.0, {}, false, PackedStringArray(["impact"]))
	_check("\"juice_on\": \"impact\"" in hinted and "if name == \"impact\"" in hinted, "copied code wires the impact")

	var slider := HSlider.new()
	slider.size = Vector2(200, 20)
	root.add_child(slider)
	var marks := EventMarks.new(slider)
	slider.add_child(marks)
	marks.size = slider.size
	var tip := marks.show_events([{"name": "impact", "frame": 3}], 18)
	_check(tip == "Events: impact on frame 4", "the tooltip names the event: %s" % tip)
	_check(marks.x_of(0) < marks.x_of(3) and marks.x_of(3) < marks.x_of(17), "ticks run along the slider")
	_check(marks.show_events([], 18) == "", "no events, no tooltip line")
	slider.free()


func _spawned() -> void:
	var stage := Node2D.new()
	root.add_child(stage)
	current_scene = stage

	# the documented one-line hook compiles and runs; finished comes after the impact
	var order := []
	var node := AnvilFX.spawn("shell-impact", Vector2.ZERO, {
		"on_event": func(name): if name == "impact": order.append(name)})
	_check(node.event_names() == PackedStringArray(["impact"]), "event_names reads effect.json")
	node.finished.connect(func(): order.append("finished"))
	await _frames(240)
	_check(order == ["impact", "finished"], "on_event hears the impact before finished: %s" % [order])

	# juice_on holds the hit-stop until the impact
	var scale_at_impact := [-1.0]
	node = AnvilFX.spawn("shell-impact/puff", Vector2.ZERO, {"hit_stop": 0.05, "juice_on": "impact"})
	_check(is_equal_approx(Engine.time_scale, 1.0), "no hit-stop at spawn with juice_on")
	node.event.connect(func(_n): scale_at_impact[0] = Engine.time_scale)
	await _frames(240)
	_check(scale_at_impact[0] >= 0.0 and scale_at_impact[0] < 1.0, "hit-stop starts on the impact: %s" % scale_at_impact[0])

	# a pooled node fires again when reused, for its new user only
	var scene: PackedScene = load(AnvilFX.scene_path("shell-impact"))
	var first_user := [0]
	var second_user := [0]
	var pooled := AnvilFX.spawn(scene, Vector2.ZERO, {"pool": true, "on_event": func(_n): first_user[0] += 1})
	await _frames(240)
	_check(Pool.is_pooled(pooled) and not pooled.is_inside_tree(), "pooled node went back")
	var again := AnvilFX.spawn(scene, Vector2.ZERO, {"pool": true, "on_event": func(_n): second_user[0] += 1})
	_check(again == pooled, "the pool reused the node")
	await _frames(240)
	_check(first_user[0] == 1 and second_user[0] == 1, "each user hears its own impact once: %s %s" % [first_user, second_user])

	# a split effect still fires its pieces' events on the parent
	var split_heard := [0]
	var split := AnvilFX.spawn("shell-impact", Vector2.ZERO, {"split_pieces": true, "loop": true,
			"on_event": func(_n): split_heard[0] += 1})
	await _frames(240)
	_check(split_heard[0] >= 1, "split pieces forward their events")
	split.queue_free()
	await _frames(2)
