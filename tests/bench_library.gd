extends SceneTree
## First-lookup benchmark: fills res:// with a big game's worth of folders and files, then times finding the
## effects by walking every folder (what the first spawn did before) and by reading anvilfx_packs.json.
## godot --headless -s tests/bench_library.gd

const PackManifest = preload("res://addons/anvilfx/pack_manifest.gd")
const Library = preload("res://addons/anvilfx/dock/library.gd")
const DUMMY = "res://bench_dummy_game"
const FANOUT = [12, 12, 12]   # folders per level: 1,728 leaf folders, like a large game's asset tree
const FILES = 8               # files per leaf folder: ~14,000 files
const RUNS = 5


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var made := _fill(DUMMY, 0)
	print("dummy tree: %d files under %s" % [made, DUMMY])
	var walk := _best(func() -> void: Library.scan())
	var listed := _best(func() -> void: Library.from_indexes(PackManifest.read()))
	AnvilFX.refresh()
	var t0 := Time.get_ticks_usec()
	AnvilFX.spawn("shell-impact", Vector2.ZERO).free()
	var first_spawn := Time.get_ticks_usec() - t0
	print("walk res:// (before): %.2f ms" % (walk / 1000.0))
	print("pack list (after)   : %.2f ms" % (listed / 1000.0))
	print("first spawn, after  : %.2f ms (includes loading the scene)" % (first_spawn / 1000.0))
	_remove(DUMMY)
	quit()


## Fastest of RUNS, so both sides are measured with the folders in the OS file cache.
func _best(work: Callable) -> int:
	var best := 1 << 62
	for i in RUNS:
		var t0 := Time.get_ticks_usec()
		work.call()
		best = mini(best, Time.get_ticks_usec() - t0)
	return best


func _fill(path: String, depth: int) -> int:
	DirAccess.make_dir_recursive_absolute(path)
	if depth == FANOUT.size():
		for i in FILES:
			FileAccess.open(path.path_join("asset_%d.png" % i), FileAccess.WRITE).store_8(0)
		return FILES
	var count := 0
	for i in FANOUT[depth]:
		count += _fill(path.path_join("dir_%d" % i), depth + 1)
	return count


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	for file in dir.get_files():
		dir.remove(file)
	for sub in dir.get_directories():
		_remove(path.path_join(sub))
	DirAccess.remove_absolute(path)
