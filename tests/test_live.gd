extends SceneTree
## Headless checks for live tuning without a game: godot --headless -s tests/test_live.gd (exits 1 on a failure).
## The game's bookkeeping (live_tune.gd), its handling of the editor's messages (live_link.gd), the editor's sites
## (live_sites.gd), the Live panel, the dock opening it, and the debugger plugin's routing. The real wire between a
## game and the editor is tests/test_live_link.gd.

const LiveTune = preload("res://addons/anvilfx/live/live_tune.gd")
const LiveLink = preload("res://addons/anvilfx/live/live_link.gd")
const LiveSites = preload("res://addons/anvilfx/dock/live_sites.gd")
const LivePanel = preload("res://addons/anvilfx/dock/live_panel.gd")
const Dock = preload("res://addons/anvilfx/dock/dock.gd")
const GAME_LINE = {"source": "res://player.gd", "line": 42, "function": "_on_hit"}
const DOCK_SIZE = Vector2(1100, 600)

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_check_tune()
	_check_link()
	_check_sites()
	await _check_panel()
	await _check_dock()
	_check_debugger()
	print("live tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _report(key: String, count: int = 1, code: Dictionary = LiveTune.code_values({})) -> Dictionary:
	return {"key": key, "what": "shell-impact", "source": "res://player.gd", "line": 42, "function": "_on_hit",
			"code": code, "count": count}


func _check_tune() -> void:
	var stack := [{"source": "res://addons/anvilfx/live/live_link.gd", "line": 3, "function": "_begin"},
			{"source": "res://addons/anvilfx/anvilfx.gd", "line": 9, "function": "spawn"}, GAME_LINE]
	_check(LiveTune.caller(stack) == GAME_LINE, "the site is the first frame outside AnvilFX")
	_check(LiveTune.caller([]).is_empty(), "no stack, no site")
	_check(LiveTune.key("shell-impact", GAME_LINE) == "shell-impact@res://player.gd:42", "a site key names effect and line")
	_check(LiveTune.key("shell-impact", {}) == "shell-impact", "with no line the key is the effect")

	var tune := LiveTune.new()
	var options := {"scale": 0.5, "shake": 4}
	var first := tune.play("shell-impact", GAME_LINE, options, 1000)
	_check(first["report"].get("count") == 1, "the first spawn of a site reports at once")
	var code: Dictionary = first["report"].get("code", {})
	_check(code.size() == LiveTune.TUNABLE.size() and code["scale"] == 0.5 and code["shake"] == 4.0 and
			code["speed"] == 1.0 and code["modulate"] == Color.WHITE and code["hit_stop"] == 0.0,
			"the report carries the code's values, defaults filled in (%s)" % code)
	_check(LiveTune.code_values({"modulate": "red", "speed": Vector2.ONE})["modulate"] == Color.WHITE and
			LiveTune.code_values({"speed": Vector2.ONE})["speed"] == 1.0, "a code value of the wrong kind reads as the default")
	_check(first["options"] == options, "untuned, the code's options are used as they are")
	_check(tune.play("shell-impact", GAME_LINE, options, 1100)["report"].is_empty(), "a site reports at most every %d ms" % LiveTune.REPORT_EVERY_MS)
	var later := tune.play("shell-impact", GAME_LINE, options, 1000 + LiveTune.REPORT_EVERY_MS)
	_check(later["report"].get("count") == 3, "a later report counts every spawn since")

	tune.tune(first["key"], {"speed": 2, "scale": 1.5, "hit_stop": 0.08, "modulate": Color.RED, "light": "bright",
			"attach": 3, "sound": 1.0})
	_check(tune.tuned(first["key"]) == {"speed": 2.0, "scale": 1.5, "hit_stop": 0.08, "modulate": Color.RED},
			"tunable options are kept, as floats or a Color; unknown ones and the wrong kind are dropped (%s)" % tune.tuned(first["key"]))
	var tuned := tune.play("shell-impact", GAME_LINE, options, 5000)
	_check(tuned["options"]["speed"] == 2.0 and tuned["options"]["scale"] == 1.5 and tuned["options"]["shake"] == 4 and
			tuned["options"]["hit_stop"] == 0.08 and tuned["options"]["modulate"] == Color.RED,
			"the next spawn takes the tuned values over the code's")
	_check(options == {"scale": 0.5, "shake": 4}, "tuning never changes the caller's options")
	_check(tuned["code"] == code, "the code's values stay known while tuned")
	_check(tune.play("shell-impact", {"source": "res://enemy.gd", "line": 7}, {}, 5000)["options"] == {},
			"the same effect from another line is not tuned")
	tune.tune(first["key"], {})
	_check(tune.play("shell-impact", GAME_LINE, options, 9000)["options"] == options, "an empty tune puts the code's values back")


func _check_link() -> void:
	_check(not EngineDebugger.is_active(), "these tests run without a debugger")
	var untouched := {"speed": 1.5}
	var live := LiveLink.begin("shell-impact", untouched)
	_check(live["options"] == untouched and live["key"] == "", "with no debugger, spawns go through untouched")

	var link := LiveLink.new()
	var stage := Node2D.new()
	root.add_child(stage)
	current_scene = stage
	var effect := AnvilFX.spawn("shell-impact", Vector2.ZERO, {"loop": true, "scale": 0.5})
	link._track(effect, "k", LiveTune.code_values({"loop": true, "scale": 0.5}))
	_check(link._on_message("tune", ["k", {"speed": 2.0}]), "a tune message is taken (prefix stripped)")
	_check(is_equal_approx(effect.speed_scale, 2.0) and is_equal_approx(effect.scale.x, 0.5), "a playing effect takes its site's new speed")
	_check(link._on_message(LiveTune.TUNE, ["k", {"scale": 2.0}]), "a tune message is taken (with its prefix)")
	_check(is_equal_approx(effect.speed_scale, 1.0) and is_equal_approx(effect.scale.x, 2.0), "a new tune replaces the last one")
	var tint := Color(1.0, 0.5, 0.2, 0.8)
	link._on_message("tune", ["k", {"modulate": tint, "holdout": 0.25, "light": 1.6, "sustain": 2.0,
			"trim_start": 40.0, "trim_end": 120.0, "hit_stop": 0.1, "shake": 8.0}])
	_check(effect.modulate == tint and is_equal_approx(effect.holdout_opacity, 0.25) and
			is_equal_approx(effect.light_opacity, 1.6) and is_equal_approx(effect.sustain_seconds, 2.0) and
			is_equal_approx(effect.trim_start_ms, 40.0) and is_equal_approx(effect.trim_end_ms, 120.0),
			"a playing effect takes its site's tint, layer mix and timing")
	_check(is_equal_approx(Engine.time_scale, 1.0), "hit-stop is for the next spawns, never set off by tuning")
	link._on_message("tune", ["k", {}])
	_check(is_equal_approx(effect.scale.x, 0.5) and effect.modulate == Color.WHITE and
			is_equal_approx(effect.light_opacity, 1.0) and is_equal_approx(effect.trim_end_ms, 0.0),
			"a reset puts the code's values back on a playing effect")
	_check(not link._on_message("other", []), "other messages are left alone")
	effect.queue_free()
	stage.queue_free()


func _check_sites() -> void:
	var sent := []
	var sites := LiveSites.new()
	sites.send = func(message: String, data: Array) -> void: sent.append([message, data])
	var opened := [0]
	sites.first_played.connect(func() -> void: opened[0] += 1)
	sites.start_run()
	sites.receive(_report("a"))
	sites.receive(_report("a", 9))
	sites.receive(_report("b", 1, {"speed": 1.5, "scale": 1.0}))
	_check(sites.sites().size() == 2 and sites.site("a")["count"] == 9, "a site is listed once, with its latest count")
	_check(opened[0] == 1, "first_played goes out once a run")
	_check(sites.value("b", "speed") == 1.5, "an untuned site plays at its code's values")
	_check(sites.value("b", "modulate") == Color.WHITE and sites.value("b", "shake") == 0.0,
			"options a report leaves out play at their defaults")
	sites.tune("a", "speed", 2.0)
	_check(sent[-1] == [LiveTune.TUNE, ["a", {"speed": 2.0}]] and sites.is_tuned("a"), "tuning tells the game")
	sites.tune("a", "speed", 1.0)
	_check(sent[-1] == [LiveTune.TUNE, ["a", {}]] and not sites.is_tuned("a"), "tuning back to the code's value drops it")
	sites.tune("a", "modulate", Color.RED)
	sites.tune("a", "shake", 6)
	sites.tune("a", "speed", Color.RED)
	_check(sent[-1] == [LiveTune.TUNE, ["a", {"modulate": Color.RED, "shake": 6.0}]] and sites.value("a", "modulate") == Color.RED,
			"a tint and a shake are tuned; a Color for a number option is ignored (%s)" % [sent[-1]])
	sites.tune("a", "modulate", Color(1, 1, 1, 0.999999))
	_check(sent[-1] == [LiveTune.TUNE, ["a", {"shake": 6.0}]], "a tint back to white drops it")
	sites.tune("a", "scale", 2.0)
	sites.reset("a")
	_check(sent[-1] == [LiveTune.TUNE, ["a", {}]] and sites.value("a", "scale") == 1.0, "Reset plays the code's values again")
	sites.stop_run()
	var before := sent.size()
	sites.tune("a", "speed", 3.0)
	_check(sent.size() == before and not sites.running(), "after the game stops nothing is sent")
	_check(LiveSites.where(_report("a")) == "player.gd:42", "a site's place reads file:line")
	var written := []
	sites.write = func(source: String, line: int, what: String, values: Dictionary) -> String:
		written.append([source, line, what, values])
		return ""
	before = sent.size()
	_check(sites.keep("a") == "" and written[-1] == ["res://player.gd", 42, "shell-impact", {"speed": 3.0}],
			"Keep writes the tuned values into the site's line, the game stopped or not")
	_check(not sites.is_tuned("a") and sites.value("a", "speed") == 3.0 and sent.size() == before,
			"kept values are the code's now; the game, playing them, is not told")
	sites.write = func(_s: String, _l: int, _w: String, _v: Dictionary) -> String: return "No AnvilFX.spawn() call at line 42."
	sites.tune("a", "scale", 2.0)
	_check(sites.keep("a") != "" and sites.is_tuned("a"), "a Keep that couldn't write leaves the site tuned")
	sites.start_run()
	_check(sites.sites().is_empty(), "a new run starts with no sites")


func _check_panel() -> void:
	var sent := []
	var sites := LiveSites.new()
	sites.send = func(message: String, data: Array) -> void: sent.append(data)
	var panel := LivePanel.new()
	panel.use_sites(sites)
	panel.size = Vector2(400, 400)
	root.add_child(panel)
	await process_frame
	_check(panel._empty.visible and panel._empty.text == LivePanel.IDLE_WORDS, "before a run the panel says to run the game")
	sites.start_run()
	sites.receive(_report("a", 3))
	await process_frame
	_check(panel.picked() == "a" and panel._tuner.visible, "the first site is picked and its sliders show")
	_check(panel._row_of["a"].text == "shell-impact   player.gd:42   ×3", "a row says what, where and how often (%s)" % panel._row_of["a"].text)
	_check(panel.slider("shake") != null and panel.tint() != null and panel._sliders.size() + 1 == LiveTune.TUNABLE.size(),
			"a slider for every number option and a Tint swatch")
	for spec in LivePanel.SLIDERS:
		_check(LiveTune.TUNABLE[spec["option"]] is float, "%s's slider is for a number option" % spec["option"])
	panel.slider("speed").value = 2.0
	_check(sent[-1] == ["a", {"speed": 2.0}], "moving Speed tunes the game")
	panel.slider("shake").value = 6.0
	_check(sent[-1] == ["a", {"speed": 2.0, "shake": 6.0}] and panel._values["shake"].text == "6 px",
			"moving Shake tunes it too, read in px (%s)" % panel._values["shake"].text)
	panel.tint().color_changed.emit(Color.CYAN)
	_check(sent[-1][1].get("modulate") == Color.CYAN, "picking a Tint tunes the game")
	_check(panel._row_of["a"].text.ends_with("•") and not panel._reset.disabled, "a tuned row wears a dot; Reset wakes")
	panel._reset.pressed.emit()
	_check(sent[-1] == ["a", {}] and is_equal_approx(panel.slider("speed").value, 1.0) and
			is_equal_approx(panel.slider("shake").value, 0.0) and panel.tint().color == Color.WHITE, "Reset puts the controls back")
	sites.receive(_report("c", 1, LiveTune.code_values({"scale": 0.5, "shake": 4, "modulate": Color(1, 0, 0, 0.5)})))
	panel.pick("c")
	_check(panel._code_note.text.begins_with("In code: scale 0.5×, shake 4 px, tint #ff000080."),
			"the note names what the code sets (%s)" % panel._code_note.text)
	_check(is_equal_approx(panel.slider("shake").value, 4.0) and panel.tint().color == Color(1, 0, 0, 0.5),
			"a picked site's controls show its code's values")
	_check(LivePanel.value_text("s", 0.08) == "0.08 s" and LivePanel.value_text("×", 1.5) == "1.5×" and
			LivePanel.value_text("ms", 120.0) == "120 ms", "values read in their units")
	_check(panel._keep.disabled, "nothing tuned, nothing to Keep")
	var written := []
	sites.write = func(_s: String, line: int, _w: String, values: Dictionary) -> String:
		written.append([line, values])
		return ""
	panel.slider("hit_stop").value = 0.08
	panel.slider("shake").value = 6.0
	panel.tint().color_changed.emit(Color.ORANGE)
	_check(not panel._keep.disabled, "a tuned site can be kept")
	panel._keep.pressed.emit()
	var kept: Dictionary = written[0][1] if written.size() == 1 else {}
	_check(written.size() == 1 and written[0][0] == 42 and kept.keys() == ["hit_stop", "shake", "modulate"] and
			is_equal_approx(kept["hit_stop"], 0.08) and is_equal_approx(kept["shake"], 6.0) and kept["modulate"] == Color.ORANGE and
			panel._kept.text == LivePanel.KEPT_WORDS % "player.gd:42", "Keep writes the tuned hit-stop, shake and tint (%s)" % [written])
	_check(panel._keep.disabled and not panel._row_of["c"].text.ends_with("•") and is_equal_approx(panel.slider("shake").value, 6.0)
			and panel.tint().color == Color.ORANGE, "once kept the row loses its dot and the controls stay")
	_check(panel._code_note.text.contains("hit-stop 0.08 s, shake 6 px, tint #ffa500"), "kept values are the code's now (%s)" % panel._code_note.text)
	sites.write = func(_s: String, _l: int, _w: String, _v: Dictionary) -> String: return "Its options are not written out."
	panel.slider("speed").value = 1.5
	panel._keep.pressed.emit()
	_check(panel._kept.text == "Its options are not written out." and not panel._keep.disabled, "a refused Keep says why and stays tuned")
	sites.stop_run()
	_check(not panel.slider("speed").editable and panel.tint().disabled and panel._status.text.begins_with("Game stopped"),
			"a stopped game's controls rest")
	panel.queue_free()


func _check_dock() -> void:
	var dock := Dock.new()
	dock.size = DOCK_SIZE
	root.add_child(dock)
	dock.reload()
	await process_frame
	_check(not dock.is_live_open(), "the Live panel starts closed")
	var sites: LiveSites = dock.live_sites()
	sites.start_run()
	var report := _report("x")
	report["what"] = "pulse-laser/muzzle"
	sites.receive(report)
	await process_frame
	_check(dock.is_live_open() and not dock._grid.visible, "a run's first spawn opens the Live panel in the browser's place")
	_check(dock._chosen.get("id") == "pulse-laser", "the picked site's effect is on the stage")
	dock._live.closed.emit()
	_check(not dock.is_live_open() and dock._grid.visible, "Done goes back to the effects")
	dock._top_bar.live_pressed.emit()
	_check(dock.is_live_open(), "the top bar's Live opens it again")
	dock.queue_free()


## The debugger plugin itself (an EditorDebuggerPlugin) only exists in the editor; it hands every message under
## LiveTune.CAPTURE to LiveSites.capture(), checked here.
func _check_debugger() -> void:
	var sites := LiveSites.new()
	_check(sites.capture(LiveTune.PLAYED, [_report("d")]) and sites.site("d").size() > 0, "a report reaches the sites")
	_check(not sites.capture("anvilfx:other", []), "unknown AnvilFX messages are left alone")
	_check(not sites.capture(LiveTune.PLAYED, []), "a report with no data is left alone")
