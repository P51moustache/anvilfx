extends RefCounted
## What a batch draws for one effect, read from its effect.json: one entry per layer of every sheet it shows, in draw
## order, with where the layer sits around the effect's origin and when it shows. Pure data; AnvilFXBatch turns each
## entry into one shader material and the shader picks every copy's frame from it.
##
## The same placement and timing the node players use: a one-sheet effect (or "id/sheet") draws its sheet on its pivot
## at onScreenPx (sheet_player.gd); a multi-sheet effect plays its sample's tracks at the sample's game scale, each in
## its window, a one-shot track holding its last frame, a looping one wrapping (sample_player.gd).

## Keyframes a track's path or opacity curve may have in a batch (shader uniform arrays have a fixed size).
const MAX_KEYS = 8


## The plan for effect data `data` (effect.json) in folder `dir`; `sheet` picks one sheet ("" = as the effect node
## plays it). Returns {life_ms, loops, fps, layers: [...], bounds: Rect2} or {error: "..."} when a batch can't draw it.
static func build(data: Dictionary, dir: String, sheet: String = "") -> Dictionary:
	var sheets: Array = data.get("sheets", [])
	if sheets.is_empty():
		return {"error": "it has no sheets"}
	if sheet == "" and sheets.size() > 1:
		if not data.has("sample"):
			return {"error": "it has several sheets and no sample to place them"}
		return _from_sample(data, dir)
	var wanted := sheet if sheet != "" else String(sheets[0]["name"])
	for entry in sheets:
		if String(entry["name"]) == wanted:
			return _from_sheet(entry, dir)
	return {"error": "it has no sheet \"%s\"" % wanted}


## One sheet on its own pivot, as a SheetPlayer draws it: shows its frames once (or loops), then ends.
static func _from_sheet(entry: Dictionary, dir: String) -> Dictionary:
	var cell := _cell(entry)
	var draw := cell * (float(entry["onScreenPx"]) / cell.x)
	var pivot := _pivot_px(entry) * (draw / cell)
	var life := int(entry["frames"]) * 1000.0 / maxf(float(entry["fps"]), 1.0)
	var place := {"origin": -pivot, "size": draw, "centre": Vector2.ZERO, "scale": 1.0,
			"from_ms": 0.0, "to_ms": life, "track_loops": bool(entry["loop"]), "loop_offset_ms": 0.0,
			"hold_last": false, "flip_v": false, "path": [], "opacity": []}
	var layers := _layers(entry, dir, place)
	return {"life_ms": life, "loops": bool(entry["loop"]), "fps": float(entry["fps"]), "layers": layers,
			"bounds": _bounds(layers)}


## Every sample track, as a SamplePlayer plays them (no piece overrides).
static func _from_sample(data: Dictionary, dir: String) -> Dictionary:
	var sample: Dictionary = data["sample"]
	var by_name := {}
	for entry in data["sheets"]:
		by_name[String(entry["name"])] = entry
	var half := Vector2(float(sample["width"]), float(sample["height"])) / 2.0
	var g := _game_scale(sample["tracks"], by_name)
	var layers: Array = []
	for track in sample["tracks"]:
		var entry: Dictionary = by_name.get(String(track["sheet"]), {})
		if entry.is_empty():
			return {"error": "a track plays sheet \"%s\", which it doesn't have" % track["sheet"]}
		if not (track.get("crop", []) as Array).is_empty():
			return {"error": "track \"%s\" has a crop curve, which a batch can't draw yet" % track["sheet"]}
		for curve in ["path", "opacity"]:
			if (track.get(curve, []) as Array).size() > MAX_KEYS:
				return {"error": "track \"%s\" has more than %d %s keys" % [track["sheet"], MAX_KEYS, curve]}
		var size := Vector2(float(track["w"]), float(track["h"]))
		var place := {"origin": (-half - size / 2.0) * g, "size": size * g,
				"centre": Vector2(float(track["x"]), float(track["y"])), "scale": g,
				"from_ms": float(track["fromMs"]), "to_ms": float(track["toMs"]),
				"track_loops": bool(track["loop"]), "loop_offset_ms": float(track.get("loopOffsetMs", 0.0)),
				"hold_last": not bool(track["loop"]), "flip_v": bool(track.get("flipY", false)),
				"path": _keys(track.get("path", []), 3), "opacity": _keys(track.get("opacity", []), 2)}
		layers.append_array(_layers(entry, dir, place))
	return {"life_ms": float(sample["durationMs"]), "loops": bool(data.get("loops", false)),
			"fps": float(sample.get("fps", 60.0)), "layers": layers, "bounds": _bounds(layers)}


## One plan entry per layer of `entry`, each with the sheet's grid and the placement `place`.
static func _layers(entry: Dictionary, dir: String, place: Dictionary) -> Array:
	var out: Array = []
	for layer in entry["layers"]:
		var one := place.duplicate(true)
		one.merge({"name": String(layer.get("name", "")), "blend": String(layer.get("blend", "normal")),
				"texture": dir.path_join(layer["file"]), "cell": _cell(entry),
				"columns": int(entry["grid"]["columns"]), "frames": int(entry["frames"]),
				"fps": float(entry["fps"])})
		out.append(one)
	return out


## Where a layer's quad is at effect time `ms` (its path moves it): Rect2 in the effect's local px.
static func rect_at(layer: Dictionary, ms: float) -> Rect2:
	var centre: Vector2 = layer["centre"]
	var path: Array = layer["path"]
	if not path.is_empty():
		centre = Vector2(interp(path, ms, 1), interp(path, ms, 2))
	return Rect2(layer["origin"] + centre * float(layer["scale"]), layer["size"])


## Where in its pass a copy is `ms` after it started: a looping effect wraps, a one-shot is -1 once it has ended (as
## the shader's vertex() does before it asks frame_at and rect_at).
static func pass_ms(plan: Dictionary, ms: float) -> float:
	var life := float(plan["life_ms"])
	if bool(plan["loops"]):
		return fposmod(ms, life)
	return ms if ms >= 0.0 and ms < life else -1.0


## The sheet frame a layer shows at effect time `ms`, or -1 when it shows nothing. The shader (batch.gdshaderinc)
## does the same sum on the graphics card; tests hold the two to the node players through this one.
static func frame_at(layer: Dictionary, ms: float) -> int:
	if ms < float(layer["from_ms"]) or ms >= float(layer["to_ms"]):
		return -1
	var played := ms - float(layer["from_ms"])
	if bool(layer["track_loops"]):
		played += float(layer["loop_offset_ms"])
	var index := int(floor(played * float(layer["fps"]) / 1000.0 + 0.000001))
	var frames := int(layer["frames"])
	if bool(layer["track_loops"]):
		return posmod(index, frames)
	if bool(layer["hold_last"]):
		return clampi(index, 0, frames - 1)
	return index if index < frames else -1


## Piecewise-linear value of `keys` ([ms, v1, v2...] rows) at `ms` in `column`, held past either end (as
## SamplePlayer.interp).
static func interp(keys: Array, ms: float, column: int) -> float:
	if ms <= float(keys[0][0]):
		return float(keys[0][column])
	for k in range(1, keys.size()):
		if ms <= float(keys[k][0]):
			var span := float(keys[k][0]) - float(keys[k - 1][0])
			if span <= 0.0:
				return float(keys[k][column])
			return lerpf(float(keys[k - 1][column]), float(keys[k][column]), (ms - float(keys[k - 1][0])) / span)
	return float(keys[keys.size() - 1][column])


## Every layer's quad wherever its path takes it (paths are linear between keys, so the key rects cover it).
static func _bounds(layers: Array) -> Rect2:
	var out := Rect2()
	var first := true
	for layer in layers:
		var times: Array = [0.0]
		for key in layer["path"]:
			times.append(float(key[0]))
		for ms in times:
			var rect := rect_at(layer, ms)
			out = rect if first else out.merge(rect)
			first = false
	return out


## The sample's game scale: the track whose sheet is drawn largest in game sets it (SamplePlayer.game_scale).
static func _game_scale(tracks: Array, by_name: Dictionary) -> float:
	var best := 0.0
	var result := 1.0
	for track in tracks:
		var on_screen := float(by_name.get(String(track["sheet"]), {}).get("onScreenPx", 0.0))
		if on_screen > best:
			best = on_screen
			result = on_screen / float(track["w"])
	return maxf(result, 0.001)


static func _keys(rows: Array, width: int) -> Array:
	var out: Array = []
	for row in rows:
		var key: Array = []
		for i in width:
			key.append(float(row[i]))
		out.append(key)
	return out


static func _cell(entry: Dictionary) -> Vector2:
	return Vector2(float(entry["grid"]["cellWidth"]), float(entry["grid"]["cellHeight"]))


static func _pivot_px(entry: Dictionary) -> Vector2:
	return Vector2(float(entry["pivot"]["px"][0]), float(entry["pivot"]["px"][1]))
