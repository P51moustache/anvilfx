@tool
extends RefCounted
## Live tuning's Keep, the editor's edge: writes a site's tuned values into its script (the text work is
## live_keep.gd's). A script open in Godot's script editor is edited there, as one undoable step the developer saves;
## any other is saved to disk through its cached resource, so the editor never holds a stale copy.

const LiveKeep = preload("live_keep.gd")


## Write `values` into the spawn call of `what` at `source`:`line`. Returns "" when it worked, else words saying why not.
static func write(source: String, line: int, what: String, values: Dictionary) -> String:
	if source == "" or source.contains("::"):
		return "This spawn's script is built into a scene; write the values in by hand."
	var editor := _open_editor(source)
	var text: String = editor.text if editor else _read(source)
	if text == "":
		return "Couldn't read %s." % source
	var out := LiveKeep.rewrite(text, line, what, values)
	if out["error"] != "":
		return out["error"]
	if editor:
		var lines: PackedStringArray = String(out["text"]).split("\n")
		editor.begin_complex_operation()
		for changed in out["lines"]:
			editor.set_line(changed, lines[changed])
		editor.end_complex_operation()
		return ""
	return _save(source, out["text"])


static func _read(source: String) -> String:
	if ResourceLoader.has_cached(source):
		var cached := load(source) as Script
		if cached and cached.source_code != "":
			return cached.source_code
	return FileAccess.get_file_as_string(source)


## Through the cached Script when there is one, so the editor opens what was written.
static func _save(source: String, text: String) -> String:
	var script := load(source) as Script if ResourceLoader.exists(source) else null
	if script == null:
		var file := FileAccess.open(source, FileAccess.WRITE)
		if file == null:
			return "Couldn't write %s." % source
		file.store_string(text)
		return ""
	script.source_code = text
	if ResourceSaver.save(script, source) != OK:
		return "Couldn't write %s." % source
	script.reload(true)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().update_file(source)
	return ""


## The script editor's text for `source` when it is open there, else null.
static func _open_editor(source: String) -> CodeEdit:
	if not Engine.is_editor_hint():
		return null
	var scripts := EditorInterface.get_script_editor().get_open_scripts()
	var editors := EditorInterface.get_script_editor().get_open_script_editors()
	if scripts.size() != editors.size():
		return null   # a help page or text file is open too, so the two lists don't pair up
	for i in scripts.size():
		if scripts[i].resource_path == source:
			return editors[i].get_base_editor() as CodeEdit
	return null
