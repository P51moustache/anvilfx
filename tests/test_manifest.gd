extends SceneTree
## Headless checks for the pack list that spares the first spawn a walk of res://:
## godot --headless -s tests/test_manifest.gd (exits 1 on a failure).

const PackManifest = preload("res://addons/anvilfx/pack_manifest.gd")
const Library = preload("res://addons/anvilfx/dock/library.gd")
const SCRATCH = "user://test_anvilfx_packs.json"
const STARTER = "res://effects/anvilfx-starter/index.json"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	# the plugin's write: the walk's packs, written once, untouched while nothing changes
	DirAccess.remove_absolute(SCRATCH)
	_check(PackManifest.read(SCRATCH) == null, "no file reads as no pack list")
	_check(PackManifest.update(SCRATCH), "first update writes the list")
	_check(PackManifest.read(SCRATCH) == PackedStringArray([STARTER]), "list holds the starter pack")
	_check(not PackManifest.update(SCRATCH), "unchanged list is not rewritten")
	_check(PackManifest.read() == Library.index_files(), "committed anvilfx_packs.json matches the project")
	_check(Library.from_indexes(PackManifest.read()) == Library.scan(), "pack list gives the same effects as a walk")

	# runtime: effects come from the pack list; an id it doesn't name falls back to one walk
	AnvilFX.refresh()
	AnvilFX.warm()
	_check(AnvilFX._loaded and not AnvilFX._walked, "warm() reads the list without walking")
	_check(AnvilFX.scene_path("shell-impact").ends_with("shell-impact.tscn"), "id found through the list")
	_check(not AnvilFX._walked, "a known id needs no walk")

	var empty := FileAccess.open(SCRATCH, FileAccess.WRITE)
	empty.store_string('{"packs": []}')
	empty.close()
	AnvilFX._manifest_path = SCRATCH
	AnvilFX.refresh()
	_check(AnvilFX.scene_path("shell-impact") != "", "a pack missing from a stale list is still found")
	_check(AnvilFX._walked, "stale list fell back to a walk")
	_check(AnvilFX.scene_path("no-such-effect") == "", "unknown id is empty")

	AnvilFX._manifest_path = "user://no_such_list.json"
	AnvilFX.refresh()
	_check(AnvilFX.ids().has("shell-impact") and AnvilFX._walked, "no list walks res:// as before")

	AnvilFX._manifest_path = PackManifest.PATH
	AnvilFX.refresh()
	DirAccess.remove_absolute(SCRATCH)
	print("manifest tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)
