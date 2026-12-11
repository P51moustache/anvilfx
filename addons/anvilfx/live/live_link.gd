extends RefCounted
## Live tuning's wire in the game: while the game runs under the editor's debugger (F5 from Godot), every spawn
## asks begin() for its options, reports its site to the AnvilFX tab, and takes the values tuned there; tuning a site
## also changes its effects still playing (a looping flame, an aura). In a release build, or any run with no
## debugger, begin() returns at once and nothing is sent. The bookkeeping is live_tune.gd's; this is the edge.

const LiveTune = preload("live_tune.gd")
const SITE_META = &"anvilfx_live_site"   # the site key on a node a spawn made (a pooled node gets it each spawn)
const CODE_META = &"anvilfx_live_code"   # the TUNABLE values its code spawned it with, to go back to on a reset
const PRUNE_AT = 64   # past this many tracked nodes for a site, forget the freed ones
## The tunable options an effect still playing takes, and its property for each (AnvilFXEffect and AnvilFXEffect3D
## share the names). "scale" is set apart: a Vector2 or Vector3. hit_stop and shake happen at the spawn only.
const PLAYING_PROPERTY = {"speed": "speed_scale", "modulate": "modulate", "holdout": "holdout_opacity",
		"light": "light_opacity", "sustain": "sustain_seconds", "trim_start": "trim_start_ms", "trim_end": "trim_end_ms"}

static var _link = null   # the one link, made on the first spawn under a debugger

var _tune := LiveTune.new()
var _playing := {}   # site key -> Array of WeakRef to the nodes it spawned


## The options for a spawn of `what` with `options`: the code's, with any tuned values over them. Returns
## {"options": ..., "key": site key or ""}; pass the result to track() once the node exists.
static func begin(what: Variant, options: Dictionary) -> Dictionary:
	if not EngineDebugger.is_active():
		return {"options": options, "key": ""}
	if _link == null:
		_link = load("res://addons/anvilfx/live/live_link.gd").new()
		EngineDebugger.register_message_capture(LiveTune.CAPTURE, _link._on_message)
	return _link._begin(what, options)


## Remember the node a spawn made, so tuning its site reaches it while it plays.
static func track(node: Node, live: Dictionary) -> void:
	if _link != null and String(live.get("key", "")) != "" and node != null:
		_link._track(node, live["key"], live["code"])


func _begin(what: Variant, options: Dictionary) -> Dictionary:
	var at := LiveTune.caller(get_stack())
	var played := _tune.play(LiveTune.label(what), at, options, Time.get_ticks_msec())
	if not played["report"].is_empty():
		EngineDebugger.send_message(LiveTune.PLAYED, [played["report"]])
	return played


func _track(node: Node, site_key: String, code: Dictionary) -> void:
	node.set_meta(SITE_META, site_key)
	node.set_meta(CODE_META, code)
	var nodes: Array = _playing.get(site_key, [])
	if nodes.size() >= PRUNE_AT:
		nodes = nodes.filter(func(ref: WeakRef) -> bool: return ref.get_ref() != null)
	nodes.append(weakref(node))
	_playing[site_key] = nodes


## A message from the editor. Godot passes it with or without the "anvilfx:" prefix depending on its version.
func _on_message(message: String, data: Array) -> bool:
	var name := message.trim_prefix(LiveTune.CAPTURE + ":")
	if name != LiveTune.TUNE.trim_prefix(LiveTune.CAPTURE + ":") or data.size() < 2 or not data[1] is Dictionary:
		return false
	var site_key := String(data[0])
	_tune.tune(site_key, data[1])
	_retune_playing(site_key)
	return true


## Put a site's values (tuned, else as its code spawned them) on its effects still playing.
func _retune_playing(site_key: String) -> void:
	var tuning := _tune.tuned(site_key)
	for ref in _playing.get(site_key, []):
		var node = ref.get_ref()
		if node == null or not node.is_inside_tree() or node.get_meta(SITE_META, "") != site_key:
			continue   # freed, idle in the pool, or reused by another site
		var values := LiveTune.with_tuning(node.get_meta(CODE_META, {}), tuning)
		for option in PLAYING_PROPERTY:
			if values.has(option):
				node.set(PLAYING_PROPERTY[option], values[option])
		if values.has("scale"):
			node.scale = (Vector3.ONE if node is Node3D else Vector2.ONE) * float(values["scale"])
