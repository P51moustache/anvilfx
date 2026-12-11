@tool
extends RefCounted
## The project's effects as a coding agent needs them: each id spawn() takes, whether it ends by itself or loops
## until freed, its size, length and named events. Pure data from the effect.json files, no nodes and no class
## names, so it runs headless in a project that was never opened in the editor (list_effects.gd prints it).

const Library = preload("dock/library.gd")
const PackManifest = preload("pack_manifest.gd")
const FrameEvents = preload("frame_events.gd")


## Every effect, from the pack list the editor keeps, or a walk of res:// when there is none (as spawn() finds them).
static func entries(manifest_path: String = PackManifest.PATH) -> Array:
	var packs = PackManifest.read(manifest_path)
	return Library.scan() if packs == null else Library.from_indexes(packs)


## One row per id spawn() takes: the whole effect, then "id/sheet" for each sheet of a multi-sheet effect.
## A row: {id, title, category, pack, px, seconds, loops, events (PackedStringArray), sheet (true for "id/sheet")}.
static func rows(effects: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for entry in effects:
		if seen.has(entry["id"]):   # an effect a bundle and a pack both hold is the same files
			continue
		seen[entry["id"]] = true
		var data = Library._read_json(entry["json"])
		var sheets: Array = data.get("sheets", []) if data is Dictionary else []
		var events := PackedStringArray()
		for sheet in sheets:
			for name in _event_names(sheet):
				if not name in events:
					events.append(name)
		# a single-sheet effect plays its sheet as made, so it loops when that sheet does
		var loops: bool = entry["loops"] or (sheets.size() == 1 and bool(sheets[0].get("loop", false)))
		out.append(_row(entry, entry["id"], loops, entry["px"], entry["seconds"], events, false))
		if sheets.size() < 2:
			continue
		for sheet in sheets:
			var id := "%s/%s" % [entry["id"], Library._file_id(String(sheet["name"]))]
			out.append(_row(entry, id, bool(sheet.get("loop", false)), float(sheet.get("onScreenPx", entry["px"])),
					float(sheet.get("durationMs", 0.0)) / 1000.0, _event_names(sheet), true))
	return out


## The rows as plain text: a heading with the line that plays one, then one aligned line per id.
static func text(rows: Array[Dictionary]) -> String:
	if rows.is_empty():
		return "No AnvilFX effects in this project. Effect packs go in res://effects/<pack>/ (a folder with an index.json).\n"
	var width := 0
	for row in rows:
		width = maxi(width, String(row["id"]).length() + (2 if row["sheet"] else 0))
	var lines := PackedStringArray([
		"AnvilFX effects in this project. Play one: AnvilFX.spawn(\"<id>\", global_point)  (3D: AnvilFX.spawn3d)",
		"one-shot = plays once and frees itself; LOOPS = plays until you free it (queue_free, or AnvilFX.release if pooled)",
		"",
	])
	for row in rows:
		var id := ("  " if row["sheet"] else "") + String(row["id"])
		var line := "%s  %s  %3d px  %4.2f s" % [id.rpad(width), "LOOPS   " if row["loops"] else "one-shot",
				roundi(row["px"]), row["seconds"]]
		if not row["sheet"]:
			line += "  %s (%s)" % [row["title"], row["category"]]
		if not (row["events"] as PackedStringArray).is_empty():
			line += "  events: " + ", ".join(row["events"])
		lines.append(line.strip_edges(false, true))
	return "\n".join(lines) + "\n"


## The rows as JSON, for a script or an agent that parses the list.
static func json(rows: Array[Dictionary]) -> String:
	var out: Array = []
	for row in rows:
		var copy := row.duplicate()
		copy["events"] = Array(row["events"])
		out.append(copy)
	return JSON.stringify(out, "\t") + "\n"


static func _row(entry: Dictionary, id: String, loops: bool, px: float, seconds: float, events: PackedStringArray,
		sheet: bool) -> Dictionary:
	return {"id": id, "title": entry["title"], "category": entry["category"], "pack": entry["pack"], "px": px,
			"seconds": seconds, "loops": loops, "events": events, "sheet": sheet}


static func _event_names(sheet: Dictionary) -> PackedStringArray:
	var names := PackedStringArray()
	for each in FrameEvents.read(sheet):
		if not each["name"] in names:
			names.append(each["name"])
	return names
