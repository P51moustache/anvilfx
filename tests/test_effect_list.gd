extends SceneTree
## Headless checks for the effect list coding agents read (addons/anvilfx/list_effects.gd):
## godot --headless -s tests/test_effect_list.gd (exits 1 on a failure).

const EffectList = preload("res://addons/anvilfx/effect_list.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _row(rows: Array[Dictionary], id: String) -> Dictionary:
	for row in rows:
		if row["id"] == id:
			return row
	return {}


func _run() -> void:
	var rows := EffectList.rows(EffectList.entries())
	var ids := PackedStringArray()
	for row in rows:
		ids.append(row["id"])

	# the list names exactly what spawn() takes, and every id it names spawns
	var known := AnvilFX.ids()
	ids.sort()
	known.sort()
	_check(ids == known, "list ids match AnvilFX.ids(): %s vs %s" % [ids, known])
	for id in ids:
		_check(AnvilFX.scene_path(id) != "", "%s resolves to a scene" % id)

	# what the guide's pitfalls rest on: which ids loop until freed, which have an impact frame
	_check(not _row(rows, "shell-impact")["loops"], "shell-impact is a one-shot")
	_check(_row(rows, "pulse-laser/flight")["loops"], "pulse-laser/flight loops until freed")
	_check(_row(rows, "repair-beam/beam")["loops"], "repair-beam/beam loops until freed")
	_check(not _row(rows, "pulse-laser")["loops"], "the whole pulse-laser plays once")
	_check("impact" in _row(rows, "shell-impact")["events"], "shell-impact lists its impact event")
	_check("impact" in _row(rows, "pulse-laser/hit")["events"], "pulse-laser/hit lists its impact event")
	_check(_row(rows, "shell-impact/puff")["sheet"] and not _row(rows, "shell-impact")["sheet"], "sheets are marked")

	# the text an agent reads: the spawn line, then one line per id with one-shot or LOOPS
	var text := EffectList.text(rows)
	_check(text.begins_with("AnvilFX effects in this project. Play one: AnvilFX.spawn("), "text starts with the spawn line")
	for line in text.split("\n"):
		if line.strip_edges().begins_with("pulse-laser/flight"):
			_check("LOOPS" in line, "flight's line says LOOPS: " + line)
		if line.begins_with("shell-impact "):
			_check("one-shot" in line and "events: impact" in line, "shell-impact's line: " + line)
	_check(EffectList.text([] as Array[Dictionary]).begins_with("No AnvilFX effects"), "empty project says so")

	# JSON for scripts: parses back to the same ids
	var parsed = JSON.parse_string(EffectList.json(rows))
	_check(parsed is Array and parsed.size() == rows.size(), "JSON holds every row")
	_check(parsed is Array and parsed[0]["events"] is Array, "events are a JSON array")

	if _failures == 0:
		print("test_effect_list: all checks passed")
	quit(1 if _failures > 0 else 0)
