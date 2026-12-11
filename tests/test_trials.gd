extends SceneTree
## Headless checks for trying paid packs before buying: godot --headless -s tests/test_trials.gd (exits 1 on a
## failure). The bundled trial pack is listed after the project's own packs until the real pack is installed, never in
## the game's pack list; its effects load, wear the trial mark in 2D and 3D (never saved into a scene), the dock shows
## Buy for them with Copy code off, and exports leave them out.

const Library = preload("res://addons/anvilfx/dock/library.gd")
const Trials = preload("res://addons/anvilfx/dock/trials.gd")
const Dock = preload("res://addons/anvilfx/dock/dock.gd")
const ActionBar = preload("res://addons/anvilfx/dock/action_bar.gd")
const Placer = preload("res://addons/anvilfx/dock/placer.gd")
const TrialMark = preload("res://addons/anvilfx/trial_mark.gd")
const TrialExport = preload("res://addons/anvilfx/trial_export.gd")
const Effect3D = preload("res://addons/anvilfx/effect_3d.gd")
const STARTER = "res://effects/anvilfx-starter/index.json"
const SLUG = "sword-combat"
const TRIAL_EFFECTS = 21   # every effect of Fantasy Melee Combat

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_check_listing()
	_check_links()
	await _check_mark()
	await _check_dock()
	_check(TrialExport.uses_trial('path="res://addons/anvilfx/trials/sword-combat/thrust/effect.json"'),
			"export warns about a scene holding a trial effect")
	_check(not TrialExport.uses_trial('path="res://effects/anvilfx-starter/pulse-laser/effect.json"'),
			"export is quiet about owned effects")
	if not _failures:
		print("trial tests: all passed")
	quit(1 if _failures else 0)


func _check_listing() -> void:
	var trials := Trials.entries(PackedStringArray([STARTER]))
	_check(trials.size() == TRIAL_EFFECTS, "the trial pack lists every effect (%d)" % trials.size())
	var all_load := true
	for entry in trials:
		var trial := Trials.of(entry)
		all_load = all_load and trial["pack"] == SLUG and String(trial["store"]).begins_with("https://") \
				and load(entry["json"]) is JSON and ResourceLoader.exists(entry["scene"])
		for scene in entry["sheet_scenes"].values():
			all_load = all_load and ResourceLoader.exists(scene)
	_check(all_load, "every trial effect has its store, json and scenes")
	var owned := PackedStringArray([STARTER, "res://effects/%s/index.json" % SLUG])
	_check(Trials.entries(owned).is_empty(), "an installed pack hides its trial")
	var walk_ids := Library.scan().map(func(e: Dictionary) -> String: return e["json"])
	_check(not walk_ids.any(func(path: String) -> bool: return path.begins_with(Trials.ROOT)),
			"trials stay out of the game's pack walk (spawn can't reach them)")
	_check(not Trials.is_trial(Library.scan()[0]), "an owned effect is no trial")


func _check_links() -> void:
	var entry: Dictionary = Trials.entries(PackedStringArray())[0]
	var url := Trials.store_url(entry, "buy")
	_check(url.begins_with(Trials.of(entry)["store"] + "?utm_source=dock&utm_medium=plugin&utm_campaign=anvilfx") and url.ends_with("utm_content=trial-buy"),
			"Buy opens the store page tagged as from the dock: " + url)
	_check(Trials.buy_label(entry) == "Buy pack  ·  " + String(Trials.of(entry)["price"]), "Buy says the price")
	_check(Trials.store_url({}, "buy") == "", "an owned effect has no store link")


func _check_mark() -> void:
	var trial: Dictionary = Trials.entries(PackedStringArray())[0]
	var parent := Node2D.new()
	root.add_child(parent)
	var node := Placer.instance(trial["scene"], parent)
	parent.add_child(node)
	await process_frame
	var marks := node.get_children(true).filter(func(c: Node) -> bool: return c is TrialMark)
	_check(node.is_trial() and marks.size() == 1 and marks[0].visible, "a placed trial effect wears the trial mark")
	_check(node.get_children().filter(func(c: Node) -> bool: return c is TrialMark).is_empty(),
			"the mark is internal, so it never saves into the scene")
	if marks.size() == 1:
		_check(node.bounds().has_point(marks[0].position), "the mark sits inside the effect's drawn area, so Fit frames it")
		node.show_trial_mark = false
		_check(not marks[0].visible, "show_trial_mark off hides it")
	var owned := Placer.instance(Library.scan()[0]["scene"], parent)
	parent.add_child(owned)
	await process_frame
	_check(not owned.is_trial() and owned.get_children(true).filter(func(c: Node) -> bool: return c is TrialMark).is_empty(),
			"an owned effect wears no mark")
	var world := Node3D.new()
	root.add_child(world)
	var billboard := Effect3D.new()
	billboard.effect = load(trial["json"])
	world.add_child(billboard)
	await process_frame
	var labels := billboard.get_children(true).filter(func(c: Node) -> bool: return c is Label3D)
	_check(billboard.is_trial() and labels.size() == 1 and labels[0].visible and labels[0].text == TrialMark.TEXT,
			"a 3D trial effect wears the mark too")
	parent.queue_free()
	world.queue_free()


func _check_dock() -> void:
	var dock := Dock.new()
	root.add_child(dock)
	dock.size = Vector2(1100, 600)
	dock.reload()
	await process_frame
	var entries: Array = dock._entries
	var first_trial := -1   # no find_custom: the tests run on Godot 4.3 too
	for i in entries.size():
		if first_trial < 0 and Trials.is_trial(entries[i]):
			first_trial = i
	_check(first_trial > 0 and entries.size() - first_trial == TRIAL_EFFECTS, "trial cards follow the owned ones")
	var bar: ActionBar = dock._actions
	dock._choose(entries[first_trial])
	_check(bar._buy.visible and bar._buy.text.begins_with("Buy pack") and bar._copy.disabled and not bar._add.disabled,
			"a trial shows Buy, keeps Try in scene and turns Copy code off")
	_check(bar._add.text.begins_with(ActionBar.TRY_WORDS), "Add reads Try in scene for a trial")
	dock._choose(entries[0])
	_check(not bar._buy.visible and not bar._copy.disabled, "an owned effect shows no Buy")
	dock.queue_free()
	await process_frame
