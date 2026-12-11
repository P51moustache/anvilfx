@tool
extends RefCounted
## Live tuning, the editor's half of the state: the spawn sites the running game reported (live/live_tune.gd), in the
## order they first played, and what the developer tuned on each. Tuning goes back to the game through `send`, which
## the debugger plugin supplies (live_debugger.gd), so this and the Live panel run in tests with no game at all.

signal changed
## The first effect of a run played: the dock opens the Live panel then.
signal first_played

const LiveTune = preload("../live/live_tune.gd")
const LiveKeepWriter = preload("live_keep_writer.gd")

## Called with (message, data) to reach the running game.
var send: Callable = func(_message: String, _data: Array) -> void: pass
## Called with (source, line, what, values) to write a site's values into its code; returns "" or why it couldn't.
var write: Callable = Callable(LiveKeepWriter, "write")

var _running := false
var _announced := false   # first_played went out for this run
var _sites: Array = []    # {key, what, source, line, function, code, count, tuned}, oldest first
var _by_key := {}         # key -> the same dictionaries


## A game run began: the last run's sites go (its tuning was never kept).
func start_run() -> void:
	_running = true
	_announced = false
	_sites.clear()
	_by_key.clear()
	changed.emit()


## The game stopped: its sites stay listed, but there is nothing left to tune.
func stop_run() -> void:
	_running = false
	changed.emit()


func running() -> bool:
	return _running


func sites() -> Array:
	return _sites


func site(key: String) -> Dictionary:
	return _by_key.get(key, {})


## A message from the game under LiveTune.CAPTURE, as the debugger plugin hands it on: true when it was AnvilFX's
## (a PLAYED report), false to leave it to others.
func capture(message: String, data: Array) -> bool:
	if message == LiveTune.PLAYED and not data.is_empty() and data[0] is Dictionary:
		receive(data[0])
		return true
	return false


## A report from the game (LiveTune.PLAYED): a new site, or a fresh count for a known one.
func receive(report: Dictionary) -> void:
	var key := String(report.get("key", ""))
	if key == "":
		return
	if not _running:
		_running = true   # a report means a game runs, even if the plugin came up after it started
	var known: Dictionary = _by_key.get(key, {})
	if known.is_empty():
		known = {"key": key, "what": String(report.get("what", "")), "source": String(report.get("source", "")),
				"line": int(report.get("line", 0)), "function": String(report.get("function", "")),
				"code": report.get("code", {}), "count": 0, "tuned": {}}
		_sites.append(known)
		_by_key[key] = known
	known["count"] = maxi(int(known["count"]), int(report.get("count", 0)))
	changed.emit()
	if not _announced:
		_announced = true
		first_played.emit()


## The value a site plays `option` at now: tuned, else as its code spawned it (a Color for a Color option, else a
## float).
func value(key: String, option: String) -> Variant:
	var fallback = LiveTune.TUNABLE.get(option, 1.0)
	var known := site(key)
	if known.is_empty():
		return fallback
	var played = LiveTune.as_option(option, known["tuned"].get(option, code_value(key, option)))
	return fallback if played == null else played


## The value a site's code spawns `option` at (its default when the code doesn't set it).
func code_value(key: String, option: String) -> Variant:
	var code = LiveTune.as_option(option, site(key).get("code", {}).get(option))
	return LiveTune.TUNABLE.get(option, 1.0) if code == null else code


## Whether a site plays anything differently from its code.
func is_tuned(key: String) -> bool:
	return not site(key).get("tuned", {}).is_empty()


## Tune `option` of a site to `amount` (a Color for a Color option, else a number) and tell the game; tuning it back
## to the code's value drops it.
func tune(key: String, option: String, amount: Variant) -> void:
	var known := site(key)
	var tuned = LiveTune.as_option(option, amount)
	if known.is_empty() or tuned == null:
		return
	if same(tuned, code_value(key, option)):
		known["tuned"].erase(option)
	else:
		known["tuned"][option] = tuned
	_send(known)


## Whether two values of one option are the same, give or take float rounding.
static func same(a: Variant, b: Variant) -> bool:
	if a is Color and b is Color:
		return (a as Color).is_equal_approx(b)
	return (a is float or a is int) and (b is float or b is int) and is_equal_approx(float(a), float(b))


## Put a site back to how its code spawns it.
func reset(key: String) -> void:
	var known := site(key)
	if known.is_empty() or known["tuned"].is_empty():
		return
	known["tuned"].clear()
	_send(known)


## Write a site's tuned values into the spawn call in its code (Keep). Returns "" when it worked, else why not. Once
## written, they are the code's values: the site is no longer tuned, and the game, still playing them, is not told.
func keep(key: String) -> String:
	var known := site(key)
	if known.is_empty() or known["tuned"].is_empty():
		return ""
	var tuned: Dictionary = known["tuned"].duplicate()
	var problem: String = write.call(known["source"], known["line"], known["what"], tuned)
	if problem == "":
		known["code"] = known["code"].duplicate()
		known["code"].merge(tuned, true)
		known["tuned"].clear()
		changed.emit()
	return problem


func _send(known: Dictionary) -> void:
	if _running:
		send.call(LiveTune.TUNE, [known["key"], known["tuned"].duplicate()])
	changed.emit()


## "shell-impact" from "res://player.gd" line 42: "player.gd:42".
static func where(known: Dictionary) -> String:
	if String(known.get("source", "")) == "":
		return ""
	return "%s:%d" % [String(known["source"]).get_file(), int(known.get("line", 0))]
