extends SceneTree
## Headless checks for live tuning's Keep: godot --headless -s tests/test_live_keep.gd (exits 1 on a failure).
## live_keep.gd writing tuned values into a spawn call's options, and live_keep_writer.gd saving a script on disk.
## The Keep button and LiveSites.keep() are in tests/test_live.gd.

const LiveKeep = preload("res://addons/anvilfx/dock/live_keep.gd")
const LiveKeepWriter = preload("res://addons/anvilfx/dock/live_keep_writer.gd")
const SCRATCH = "user://live_keep_scratch.gd"

var _failures := 0


func _initialize() -> void:
	_check_rewrite()
	_check_options_kinds()
	_check_refusals()
	_check_writer()
	print("live keep tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


## Line `line` of `text` with `values` kept, or the error words.
func _kept(text: String, line: int, values: Dictionary, what: String = "shell-impact") -> String:
	var out := LiveKeep.rewrite(text, line, what, values)
	return out["error"] if out["error"] != "" else out["text"]


func _check_rewrite() -> void:
	var bare := "func _on_hit():\n\tAnvilFX.spawn(\"shell-impact\", global_position)\n\tqueue_free()\n"
	_check(_kept(bare, 2, {"speed": 0.8}) == bare.replace("global_position)", "global_position, {\"speed\": 0.8})"),
			"a call with no options gets them")
	var some := "\tAnvilFX.spawn(\"shell-impact\", p, {\"scale\": 2.0, \"shake\": 4})\n"
	_check(_kept(some, 1, {"scale": 1.25, "speed": 1.4}) == "\tAnvilFX.spawn(\"shell-impact\", p, {\"scale\": 1.25, \"shake\": 4, \"speed\": 1.4})\n",
			"a set option is replaced, a new one added after the last (%s)" % _kept(some, 1, {"scale": 1.25, "speed": 1.4}))
	var empty := "AnvilFX.spawn3d(\"shell-impact\", hit.position, {})\n"
	_check(_kept(empty, 1, {"speed": 0.5}) == "AnvilFX.spawn3d(\"shell-impact\", hit.position, {\"speed\": 0.5})\n", "spawn3d and an empty literal")
	var lua := "AnvilFX.spawn('shell-impact', p, {scale = 2})\n"
	_check(_kept(lua, 1, {"scale": 3.0}) == "AnvilFX.spawn('shell-impact', p, {scale = 3})\n", "Lua-style keys are found too")
	var spread := "\tAnvilFX.spawn(\"shell-impact\", p, {\n\t\t\"scale\": 2,  # big\n\t\t\"on_event\": func(n): print(n, \"x,}\"),\n\t})\n\tnext()\n"
	var out := LiveKeep.rewrite(spread, 4, "shell-impact", {"scale": 0.5, "speed": 2.0})
	_check(out["error"] == "" and out["text"] == spread.replace("\"scale\": 2,", "\"scale\": 0.5,")
			.replace("\"x,}\"),", "\"x,}\"), \"speed\": 2,"), "a call over several lines, named by its last (%s)" % out["text"])
	_check(out["lines"] == [1, 2] and out["text"].count("\n") == spread.count("\n"), "only the call's lines change; none are added")
	var two := "AnvilFX.spawn(\"a\", p)\nAnvilFX.spawn(\"shell-impact\", p)\n"
	_check(_kept(two, 2, {"speed": 2.0}) == "AnvilFX.spawn(\"a\", p)\nAnvilFX.spawn(\"shell-impact\", p, {\"speed\": 2})\n", "the call on the site's line, not one above")
	var same_line := "AnvilFX.spawn(\"a\", p); AnvilFX.spawn(\"shell-impact\", p)\n"
	_check(_kept(same_line, 1, {"speed": 2.0}).ends_with("AnvilFX.spawn(\"shell-impact\", p, {\"speed\": 2})\n"), "two calls on a line: the one spawning the site's effect")
	var wrapper := "func burst(id, at):\n\tAnvilFX.spawn(id, at, {\"pool\": true})\n"
	_check(_kept(wrapper, 2, {"scale": 2.0}) == wrapper.replace("true}", "true, \"scale\": 2}"), "a wrapper passing the id through still works")


func _check_options_kinds() -> void:
	_check(LiveKeep.literal(0.8) == "0.8" and LiveKeep.literal(2.0) == "2" and LiveKeep.literal(3) == "3", "numbers as the dock's Copy code writes them")
	_check(LiveKeep.literal(Color(1, 0.5, 0)) == "Color(\"ff8000ff\")", "a colour (%s)" % LiveKeep.literal(Color(1, 0.5, 0)))
	_check(LiveKeep.literal(true) == "true" and LiveKeep.literal(Vector2(1, 0.5)) == "Vector2(1, 0.5)", "bools and vectors")
	_check(LiveKeep.literal("a\"b") == "\"a\\\"b\"", "strings quoted and escaped")


func _check_refusals() -> void:
	var variable := "AnvilFX.spawn(\"shell-impact\", p, HIT_OPTIONS)\n"
	_check(_kept(variable, 1, {"speed": 2.0}).begins_with("Its options are not written out"), "options in a variable are left alone, with what to set")
	_check(_kept("print(1)\n", 1, {"speed": 2.0}).begins_with("No AnvilFX.spawn()"), "no call on the line")
	_check(_kept("AnvilFX.spawn(\"shell-impact\", p)\n", 9, {"speed": 2.0}).begins_with("No AnvilFX.spawn()"), "a line past the end")
	var far := "AnvilFX.spawn(\"shell-impact\", p)\n" + "pass\n".repeat(LiveKeep.LINES_ABOVE + 2)
	_check(_kept(far, LiveKeep.LINES_ABOVE + 2, {"speed": 2.0}).begins_with("No AnvilFX.spawn()"), "a closed call above is not the site's")
	_check(_kept("# AnvilFX.spawn(\"shell-impact\", p)\n", 1, {"speed": 2.0}).begins_with("No AnvilFX.spawn()"), "a commented-out call is not written into")
	_check(LiveKeepWriter.write("res://level.tscn::GDScript_x", 3, "a", {"speed": 2.0}).contains("built into a scene"), "a built-in script is refused")


func _check_writer() -> void:
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string("extends Node\n\n\nfunc hit(p: Vector2) -> void:\n\tAnvilFX.spawn(\"shell-impact\", p)\n")
	file.close()
	var problem := LiveKeepWriter.write(SCRATCH, 5, "shell-impact", {"scale": 1.5})
	var written := FileAccess.get_file_as_string(SCRATCH)
	_check(problem == "" and written.ends_with("\tAnvilFX.spawn(\"shell-impact\", p, {\"scale\": 1.5})\n"), "the writer saves the script (%s)" % problem)
	_check(LiveKeepWriter.write("user://missing.gd", 1, "a", {"speed": 2.0}).begins_with("Couldn't read"), "a missing script says so")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
