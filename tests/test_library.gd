extends SceneTree
## Headless checks for the effect list (dock/library.gd) and AnvilFX's id lookup:
## godot --headless -s tests/test_library.gd (exits 1 on a failure).

const Library = preload("res://addons/anvilfx/dock/library.gd")
const STARTER = "res://effects/anvilfx-starter"
const SCRATCH = "user://test_library"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_starter()
	_odd_packs()
	_filters()
	_names()
	_lookup()
	print("library tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


# the starter pack scans into four entries in pack order, each with what the dock and spawn() need
func _starter() -> void:
	var entries := Library.scan()
	var ids := entries.map(func(e): return e["id"])
	_check(ids == ["pulse-laser", "shell-impact", "command-ping", "repair-beam"], "scan lists the starter in pack order (%s)" % [ids])
	_check(Library.index_files() == PackedStringArray([STARTER + "/index.json"]), "only the starter's index.json (addons skipped)")
	_check(Library.from_indexes(Library.index_files()) == entries, "from_indexes reads what scan walks")
	var shell: Dictionary = entries[1]
	_check(shell["title"] == "Shell Impact" and shell["category"] == "Bursts", "title and category")
	_check(shell["pack"] == "AnvilFX Starter" and shell["ground"] == "#0b1626", "pack title and ground")
	_check(shell["json"] == STARTER + "/shell-impact/effect.json", "effect.json path")
	_check(shell["scene"] == STARTER + "/shell-impact/shell-impact.tscn", "whole-effect scene")
	_check(shell["sheets"] == ["puff", "scuff"], "sheet names in pack order")
	_check(shell["sheet_scenes"]["scuff"] == STARTER + "/shell-impact/shell-impact-scuff.tscn", "one scene per sheet")
	_check(is_equal_approx(shell["px"], 64.0) and is_equal_approx(shell["seconds"], 0.3) and not shell["loops"], "size, length, loops")
	for entry in entries:
		var paths: Array = [entry["scene"]] + entry["sheet_scenes"].values()
		for path in paths:
			_check(ResourceLoader.exists(path), "%s exists" % path)


# packs on disk the way users make them: no "packs" groups, no title, a broken effect, one-sheet effects, nesting
func _odd_packs() -> void:
	_write(SCRATCH + "/plain/index.json", {"effects": ["spark", "broken", "missing"]})
	_write(SCRATCH + "/plain/spark/effect.json", {"id": "spark", "sheets": [{"name": "Hit Spark"}]})
	_write(SCRATCH + "/plain/broken/effect.json", {"id": "broken"})   # no sheets
	_write(SCRATCH + "/deep/er/index.json", {"title": "Deep", "ground": "#112233", "effects": ["glow"]})
	_write(SCRATCH + "/deep/er/glow/effect.json", {"id": "glow", "title": "Glow", "category": "Auras",
			"onScreenPx": 40, "durationMs": 500, "loops": true, "sheets": [{"name": "a"}, {"name": "Big Glow"}]})
	_write(SCRATCH + "/.hidden/index.json", {"effects": ["spark"]})
	_write(SCRATCH + "/not-json/index.json", null)
	var entries := Library.scan(SCRATCH)
	_check(entries.size() == 2, "a broken or missing effect and hidden or unreadable packs are skipped (%d)" % entries.size())
	if entries.size() != 2:
		return
	var glow: Dictionary = entries[0]
	var spark: Dictionary = entries[1]
	_check(glow["pack"] == "Deep" and glow["ground"] == "#112233", "a nested pack is found with its title")
	_check(glow["sheet_scenes"] == {"a": SCRATCH + "/deep/er/glow/glow-a.tscn",
			"Big Glow": SCRATCH + "/deep/er/glow/glow-big-glow.tscn"}, "sheet scenes use file ids")
	_check(glow["loops"] and glow["px"] == 40.0 and glow["seconds"] == 0.5, "numbers read")
	_check(spark["pack"] == "plain", "no title: the pack is named for its folder")
	_check(spark["title"] == "spark" and spark["category"] == "Other", "no title or category: id and Other")
	_check(spark["sheet_scenes"].is_empty() and spark["px"] == 0.0, "a one-sheet effect has no sheet scenes")
	_check(Library.scene_for(spark, "Hit Spark") == spark["scene"], "a one-sheet effect's sheet is its own scene")
	_check(Library.scan(SCRATCH + "/nowhere").is_empty(), "a missing folder scans to nothing")
	_remove(SCRATCH)


func _filters() -> void:
	var entries := Library.scan()
	var ids := func(list: Array) -> Array: return list.map(func(e): return e["id"])
	_check(Library.filter(entries, "all", "", "", []) == entries, "all with no search keeps every entry")
	_check(ids.call(Library.filter(entries, "category", "Beams", "", [])) == ["repair-beam"], "by category")
	_check(Library.filter(entries, "pack", "AnvilFX Starter", "", []).size() == 4, "by pack")
	_check(Library.filter(entries, "pack", "Other Pack", "", []).is_empty(), "an unknown pack matches nothing")
	_check(ids.call(Library.filter(entries, "favourites", "", "", ["command-ping"])) == ["command-ping"], "favourites")
	_check(ids.call(Library.filter(entries, "all", "", "  PULSE  ", [])) == ["pulse-laser"], "search ignores case and spaces")
	_check(ids.call(Library.filter(entries, "all", "", "beam repair", [])) == ["repair-beam"], "every word must match, any order")
	_check(Library.filter(entries, "all", "", "beam laser", []).is_empty(), "words split across effects match nothing")
	_check(ids.call(Library.filter(entries, "all", "", "starter bursts", [])) == ["shell-impact"], "search covers pack and category")
	_check(ids.call(Library.filter(entries, "category", "Bursts", "laser", [])).is_empty(), "group and search both apply")
	_check(Library.packs(entries) == [["AnvilFX Starter", 4]], "packs tally")
	_check(Library.categories(entries) == [["Projectiles", 1], ["Bursts", 1], ["Markers", 1], ["Beams", 1]], "categories tally in order met")
	var twice := entries + [entries[0].duplicate()]   # the same effect found twice (a copy and a trial)
	twice[-1]["category"] = "Elsewhere"
	_check(ids.call(Library.filter(twice, "all", "", "", [])) == ids.call(entries), "an id found twice lists once")
	_check(Library.categories(twice) == Library.categories(entries), "a second copy adds no category count")
	_check(Library.size_line(entries[1]) == "64 px  ·  0.30 s", "size line (%s)" % Library.size_line(entries[1]))
	_check(Library.scene_for(entries[0], "hit").ends_with("pulse-laser-hit.tscn"), "scene_for a sheet")
	_check(Library.scene_for(entries[0], "") == entries[0]["scene"], "scene_for the whole effect")


func _names() -> void:
	_check(Library._file_id("Hit Spark") == "hit-spark", "file id: lower case, spaces to dashes")
	_check(Library._file_id("  Big__Boom!! 2 ") == "big-boom-2", "file id: runs collapse, ends trimmed")
	_check(Library._file_id("ping-move") == "ping-move", "file id: already one")


# AnvilFX's own id lookup over the same list
func _lookup() -> void:
	var ids := AnvilFX.ids()
	_check("shell-impact" in ids and "shell-impact/scuff" in ids and "repair-beam/emitter" in ids, "ids lists effects and sheets")
	_check(ids.size() == 4 + 3 + 2 + 2 + 5, "ids: one per effect and per sheet of each (%d)" % ids.size())
	_check(AnvilFX.scene_path("pulse-laser", "hit") == AnvilFX.scene_path("pulse-laser/hit"), "a sheet by argument or slash")
	_check(AnvilFX.scene_path("pulse-laser/Hit").ends_with("pulse-laser-hit.tscn"), "sheet names match by file id")
	_check(AnvilFX.scene_path("pulse-laser/nope") == "" and AnvilFX.scene_path("nope") == "", "unknown names give \"\"")


func _write(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data) if data != null else "{ not json")


func _remove(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove(dir_path.path_join(sub))
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(dir_path)
