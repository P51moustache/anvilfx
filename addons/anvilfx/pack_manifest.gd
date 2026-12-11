@tool
extends RefCounted
## The list of AnvilFX packs in a project (the res:// path of each pack's index.json), kept in one small file so
## the game finds its effects without walking every folder under res:// on the first spawn. The editor plugin
## rewrites it whenever the project's files change; it ships with the game like any other .json.
##
##     {"packs": ["res://effects/anvilfx-starter/index.json"]}

const Library = preload("dock/library.gd")
const PATH = "res://anvilfx_packs.json"


## Walk `root` for packs and write the list to `path` if it changed. Returns true when the file was written.
static func update(path: String = PATH, root: String = "res://") -> bool:
	var packs := Library.index_files(root)
	if read(path) == packs:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("AnvilFX: can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify({"packs": Array(packs)}, "\t") + "\n")
	return true


## The packs listed in `path`, or null when there is no such file or it isn't a pack list.
static func read(path: String = PATH) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("packs") is Array:
		return null
	return PackedStringArray(data["packs"])
