extends RefCounted
## Live tuning, the game's half, pure: which spawn sites have played, and the values the AnvilFX tab set for them.
## A site is one effect spawned from one line of game code ("shell-impact" from player.gd:42), so the same effect
## fired from two places tunes apart. AnvilFX.spawn() asks play() for each spawn: it gets the options to use (the
## code's, with any tuned values put over them) and, now and then, a report for the editor. live_link.gd carries
## both over the debugger; nothing here touches the engine, so tests call it directly.
##
## The protocol, shared with the editor's half (dock/live_sites.gd):
##   game -> editor  PLAYED [report]        report: {key, what, source, line, function, code: {option: value}, count}
##   editor -> game  TUNE   [key, values]   values: {option: value}; an empty one puts the code's values back

const CAPTURE = "anvilfx"
const PLAYED = "anvilfx:played"
const TUNE = "anvilfx:tune"
## The options a site can be tuned in, with the value spawn() uses when the code doesn't set one. A Color one takes
## Colors, the rest floats. The Live panel (dock/live_panel.gd) shows a control for each; live_link.gd puts the ones
## an effect can change mid-play on its effects still playing (hit_stop and shake happen once, at the spawn).
const TUNABLE = {"speed": 1.0, "scale": 1.0, "modulate": Color.WHITE, "holdout": 1.0, "light": 1.0, "sustain": 0.0,
		"trim_start": 0.0, "trim_end": 0.0, "hit_stop": 0.0, "shake": 0.0}
## A site reports its first spawn at once, then at most this often: heavy fire spawns hundreds a second, and the
## dock only needs a live count.
const REPORT_EVERY_MS = 250
const OWN_SCRIPTS = "res://addons/anvilfx/"   # frames in these are AnvilFX itself, not the game line that spawned

var _sites := {}   # key -> {count, reported_ms}
var _tuned := {}   # key -> {option: value}


## The game's frame in a get_stack(): the first one outside AnvilFX ({} when there is none, as in a release build).
static func caller(stack: Array) -> Dictionary:
	for frame in stack:
		if not String(frame.get("source", "")).begins_with(OWN_SCRIPTS):
			return frame
	return {}


## What was spawned, as words: an id, a path, or a PackedScene's path.
static func label(what: Variant) -> String:
	if what is Resource:
		return (what as Resource).resource_path
	return String(what)


## The site key for `what` spawned from stack frame `at`.
static func key(what: String, at: Dictionary) -> String:
	if at.is_empty():
		return what
	return "%s@%s:%d" % [what, at.get("source", ""), int(at.get("line", 0))]


## A spawn of `what` (label()) from frame `at` with `options`, at `now_ms`. Returns {key, options, code, report}: the
## options to spawn with, the TUNABLE values as the code set them, and the report to send the editor ({} when this
## site reported too recently).
func play(what: String, at: Dictionary, options: Dictionary, now_ms: int) -> Dictionary:
	var site_key := key(what, at)
	var site: Dictionary = _sites.get(site_key, {"count": 0, "reported_ms": -REPORT_EVERY_MS})
	site["count"] += 1
	_sites[site_key] = site
	var code := code_values(options)
	var report := {}
	if site["count"] == 1 or now_ms - int(site["reported_ms"]) >= REPORT_EVERY_MS:
		site["reported_ms"] = now_ms
		report = {"key": site_key, "what": what, "source": String(at.get("source", "")), "line": int(at.get("line", 0)),
				"function": String(at.get("function", "")), "code": code, "count": site["count"]}
	return {"key": site_key, "options": with_tuning(options, _tuned.get(site_key, {})), "code": code, "report": report}


## Set the tuned values for a site (only TUNABLE options of their kind: Colors, else numbers as floats); an empty
## `values` puts the code's back.
func tune(site_key: String, values: Dictionary) -> void:
	var kept := {}
	for option in values:
		var value = as_option(option, values[option])
		if value != null:
			kept[option] = value
	if kept.is_empty():
		_tuned.erase(site_key)
	else:
		_tuned[site_key] = kept


func tuned(site_key: String) -> Dictionary:
	return _tuned.get(site_key, {})


## `value` as TUNABLE `option` takes it (a Color, else a float), or null when the option isn't tunable or the value
## is the wrong kind.
static func as_option(option: Variant, value: Variant) -> Variant:
	if not TUNABLE.has(option):
		return null
	if TUNABLE[option] is Color:
		return value if value is Color else null
	return float(value) if value is float or value is int else null


## The TUNABLE options as the code spawns them (their defaults where it doesn't set them or sets the wrong kind).
static func code_values(options: Dictionary) -> Dictionary:
	var out := {}
	for option in TUNABLE:
		var value = as_option(option, options.get(option, TUNABLE[option]))
		out[option] = TUNABLE[option] if value == null else value
	return out


## `options` with `tuning` put over them (a copy; the caller's dictionary is left alone).
static func with_tuning(options: Dictionary, tuning: Dictionary) -> Dictionary:
	if tuning.is_empty():
		return options
	var out := options.duplicate()
	out.merge(tuning, true)
	return out
