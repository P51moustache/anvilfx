@tool
extends RefCounted
## The named moments of one sheet (an impact, a muzzle's flash peak) and which of them playback has just passed.
## A sheet lists them in effect.json, by the sheet's own frame index (0 is the first frame):
##
##     "events": [{"name": "impact", "frame": 3}]
##
## Playback reports how far it has got as a pass index: frames since the first frame of the pass (after any
## trim), unwrapped, so a loop's second cycle carries on counting. advance() returns the names on every frame from
## the last reported index up to the new one, so a frame skipped by a fast speed or a long frame still fires. Only
## the furthest index reached counts: a sustain's ping-pong going back over a frame doesn't fire it twice.

const NOT_STARTED = -1000000000   # a pass index below any real one

var _names := {}                  # sheet frame -> PackedStringArray of event names
var _reached: int = NOT_STARTED   # the furthest pass index whose events have fired


## The sheet's events, checked: [{"name": String, "frame": int}] with frames inside the sheet, in frame order.
## With `warn`, an event off the sheet's frames is reported (once, when a player is built).
static func read(sheet: Dictionary, warn: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var listed = sheet.get("events", [])
	if not listed is Array:
		return out
	var frames := int(sheet.get("frames", 1))
	for entry in listed:
		if not entry is Dictionary or String(entry.get("name", "")) == "":
			continue
		var frame := int(entry.get("frame", -1))
		if frame < 0 or frame >= frames:
			if warn:
				push_warning("AnvilFX: event \"%s\" of sheet \"%s\" is on frame %d; the sheet has frames 0 to %d." \
						% [entry["name"], sheet.get("name", ""), frame, frames - 1])
			continue
		out.append({"name": String(entry["name"]), "frame": frame})
	out.sort_custom(func(a, b): return a["frame"] < b["frame"])
	return out


func _init(sheet: Dictionary = {}) -> void:
	for entry in read(sheet, true):
		var names: PackedStringArray = _names.get(entry["frame"], PackedStringArray())
		names.append(entry["name"])
		_names[entry["frame"]] = names


func is_empty() -> bool:
	return _names.is_empty()


## Treat everything up to pass index `pass_index` as already passed: after play() (one below the first frame, so
## it fires) or a seek (the frame held, so resuming doesn't fire it again).
func hold(pass_index: int) -> void:
	_reached = pass_index


## The event names on the frames from the last index reached up to `pass_index`. `start` is the sheet frame at pass
## index 0 and `count` the frames in one pass; a one-shot only has indexes 0 to count - 1, a loop wraps.
func advance(pass_index: int, start: int, count: int, looping: bool) -> PackedStringArray:
	var out := PackedStringArray()
	if pass_index <= _reached:
		return out
	var from := _reached + 1
	_reached = pass_index
	if _names.is_empty() or count <= 0:
		return out
	var to := pass_index
	if looping:
		from = maxi(from, to - count + 1)   # one cycle at most, however far it jumped
	else:
		from = maxi(from, 0)
		to = mini(to, count - 1)
	for index in range(from, to + 1):
		var frame := start + (posmod(index, count) if looping else index)
		if _names.has(frame):
			out.append_array(_names[frame])
	return out
