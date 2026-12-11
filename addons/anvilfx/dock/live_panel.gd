@tool
extends VBoxContainer
## Live tuning, shown in place of the browser while the game runs: every effect the game played, by the line of
## code that spawned it and how often, and for the picked one a slider per spawn option (speed, scale, light,
## holdout, timing, hit-stop, shake) and a Tint swatch that change its next spawns (and its effects still playing)
## in the running game, and Keep, which writes them into that line's code. It shows and edits a LiveSites
## (live_sites.gd); the dock
## decides when it opens.

signal closed
## A site was picked: `what` is what its code spawns ("shell-impact", "pulse-laser/muzzle" or a path).
signal site_picked(what: String)

const LiveSites = preload("live_sites.gd")
const LiveTune = preload("../live/live_tune.gd")
const Look = preload("look.gd")
const Speed = preload("speed.gd")
const LABEL_WIDTH = 64
const VALUE_WIDTH = 52
const COLUMNS = 2   # the controls in two columns, as the Pieces panel lays them out, so ten fit in five rows
## A slider per number option in LiveTune.TUNABLE, in the order they show (read across the columns): its words, its
## range (a code value past it still shows), its step and how its value reads (see value_text()).
const SLIDERS = [
	{"option": "speed", "words": "Speed", "low": Speed.MIN, "high": Speed.MAX, "step": 0.05, "unit": "×"},
	{"option": "scale", "words": "Scale", "low": 0.25, "high": 3.0, "step": 0.05, "unit": "×"},
	{"option": "light", "words": "Light", "low": 0.0, "high": 2.0, "step": 0.05, "unit": ""},
	{"option": "holdout", "words": "Holdout", "low": 0.0, "high": 1.0, "step": 0.05, "unit": ""},
	{"option": "hit_stop", "words": "Hit-stop", "low": 0.0, "high": 0.3, "step": 0.01, "unit": "s"},
	{"option": "shake", "words": "Shake", "low": 0.0, "high": 24.0, "step": 0.5, "unit": "px"},
	{"option": "sustain", "words": "Sustain", "low": 0.0, "high": 5.0, "step": 0.1, "unit": "s"},
	{"option": "trim_start", "words": "Trim start", "low": 0.0, "high": 1000.0, "step": 10.0, "unit": "ms"},
	{"option": "trim_end", "words": "Trim end", "low": 0.0, "high": 1000.0, "step": 10.0, "unit": "ms"},
]
const TINT = "modulate"   # the Color option, on the Tint swatch
const IDLE_WORDS = "Run your game (F5) and every effect it spawns shows up here, by the line that spawned it."
const WAITING_WORDS = "The game is running. Spawn an effect in it to tune it here."
const NOTE_WORDS = "Changes reach this line's next spawns and its effects still playing (hit-stop and shake: its next " + \
		"spawns). Keep writes them into the code."
const KEPT_WORDS = "Written into %s."

var _sites: LiveSites = null
var _picked := ""
var _syncing := false
var _status := Label.new()
var _rows := VBoxContainer.new()
var _row_of := {}   # site key -> its Button
var _group := ButtonGroup.new()
var _empty := Label.new()
var _tuner := VBoxContainer.new()
var _site_title := Label.new()
var _sliders := {}   # option -> its HSlider
var _values := {}    # option -> the Label reading its value
var _tint := ColorPickerButton.new()
var _code_note := Label.new()
var _reset := Button.new()
var _keep := Button.new()
var _kept := Label.new()   # what the last Keep did, or why it couldn't


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_build_header())
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.modulate = Look.MUTED
	add_child(_empty)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", int(Look.px(self, 2)))
	scroll.add_child(_rows)
	add_child(scroll)
	add_child(_build_tuner())
	_refresh()


## Show and edit `sites`.
func use_sites(sites: LiveSites) -> void:
	_sites = sites
	_sites.changed.connect(_refresh)
	if is_node_ready():
		_refresh()


## The site whose sliders show ("" none).
func picked() -> String:
	return _picked


## The slider for a number option of LiveTune.TUNABLE ("speed", "shake", ...).
func slider(option: String) -> HSlider:
	return _sliders.get(option)


## The Tint swatch (the "modulate" option).
func tint() -> ColorPickerButton:
	return _tint


func pick(key: String) -> void:
	_picked = key
	if _row_of.has(key):
		_row_of[key].set_pressed_no_signal(true)
	_sync_tuner()
	var known := _sites.site(key) if _sites else {}
	_kept.text = ""
	if not known.is_empty():
		site_picked.emit(known["what"])


## The words a site's row shows: what it spawns, where from, how often, and a dot when it plays tuned.
static func row_text(known: Dictionary, tuned: bool) -> String:
	var where := LiveSites.where(known)
	var words: String = known["what"] + ("   " + where if where != "" else "") + "   ×%d" % int(known["count"])
	return words + ("   •" if tuned else "")


## How a slider's value reads: "×" a multiple (1.5×), "s" seconds, "ms" milliseconds, "px" pixels, "" a plain number.
static func value_text(unit: String, amount: float) -> String:
	if unit == "×":
		return Speed.label(amount)
	var number := Speed.number(snappedf(amount, 0.01))
	return number if unit == "" else "%s %s" % [number, unit]


## The options a site's code sets away from their defaults, as words: "scale 0.5×, shake 4 px" ("" for none).
static func code_text(code: Dictionary) -> String:
	var parts := []
	for spec in SLIDERS:
		var amount = code.get(spec["option"])
		if (amount is float or amount is int) and not is_equal_approx(float(amount), float(LiveTune.TUNABLE[spec["option"]])):
			parts.append("%s %s" % [spec["option"].replace("_", "-"), value_text(spec["unit"], float(amount))])
	var tint_color = code.get(TINT)
	if tint_color is Color and not (tint_color as Color).is_equal_approx(LiveTune.TUNABLE[TINT]):
		parts.append("tint #%s" % (tint_color as Color).to_html(tint_color.a < 1.0))
	return ", ".join(parts)


func _build_header() -> Control:
	var line := HBoxContainer.new()
	var head := Label.new()
	head.text = "Live"
	head.theme_type_variation = Look.TITLE
	line.add_child(head)
	_status.theme_type_variation = Look.SMALL
	_status.modulate = Look.MUTED
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_status)
	var done := Button.new()
	done.text = "Done"
	done.tooltip_text = "Back to the effects"
	done.pressed.connect(func() -> void: closed.emit())
	line.add_child(done)
	return line


func _build_tuner() -> Control:
	_tuner.add_theme_constant_override("separation", int(Look.px(self, 4)))
	_tuner.add_child(HSeparator.new())
	var line := HBoxContainer.new()
	_site_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_site_title.clip_text = true
	_site_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(_site_title)
	_reset.text = "Reset"
	_reset.theme_type_variation = Look.FLAT
	_reset.tooltip_text = "Play this line as its code spawns it again"
	_reset.pressed.connect(func() -> void: _sites.reset(_picked))
	line.add_child(_reset)
	_keep.text = "Keep"
	_keep.tooltip_text = "Write these values into the spawn line's options"
	_keep.pressed.connect(_on_keep)
	line.add_child(_keep)
	_tuner.add_child(line)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", int(Look.px(self, 12)))
	for spec in SLIDERS:
		grid.add_child(_slider_row(spec))
	grid.add_child(_tint_row())
	_tuner.add_child(grid)
	_code_note.theme_type_variation = Look.SMALL
	_code_note.modulate = Look.MUTED
	_code_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tuner.add_child(_code_note)
	_kept.theme_type_variation = Look.SMALL
	_kept.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tuner.add_child(_kept)
	return _tuner


## Keep works with the game stopped too: the last run's sites and their tuning stay listed until the next run.
func _on_keep() -> void:
	var where := LiveSites.where(_sites.site(_picked))
	var problem := _sites.keep(_picked)
	_kept.text = KEPT_WORDS % where if problem == "" else problem
	_kept.modulate = Look.MUTED if problem == "" else Look.WARN


func _slider_row(spec: Dictionary) -> Control:
	var option: String = spec["option"]
	var row := _row(spec["words"])
	var slider := HSlider.new()
	slider.min_value = spec["low"]
	slider.max_value = spec["high"]
	slider.step = spec["step"]
	slider.allow_greater = true   # a code value past the range still shows
	slider.allow_lesser = true
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(amount: float) -> void:
		_values[option].text = value_text(spec["unit"], amount)
		if not _syncing and _picked != "":
			_sites.tune(_picked, option, amount))
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = Look.px(self, VALUE_WIDTH)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	_sliders[option] = slider
	_values[option] = value_label
	return row


func _tint_row() -> Control:
	var row := _row("Tint")
	_tint.edit_alpha = true   # the tint's alpha fades the effect, as the modulate option does
	_tint.focus_mode = Control.FOCUS_NONE
	_tint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tint.tooltip_text = "Tint and fade this line's effects (the modulate option)"
	_tint.color_changed.connect(func(color: Color) -> void:
		if not _syncing and _picked != "":
			_sites.tune(_picked, TINT, color))
	row.add_child(_tint)
	return row


## A row of the tuner's grid, with its words.
func _row(words: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", int(Look.px(self, 6)))
	var label := Look.muted(words)
	label.custom_minimum_size.x = Look.px(self, LABEL_WIDTH)
	row.add_child(label)
	return row


func _refresh() -> void:
	if not is_node_ready() or _sites == null:
		return
	var sites := _sites.sites()
	_status.text = ("Game running" if _sites.running() else "Game stopped") + \
			("  ·  %d effect%s" % [sites.size(), "" if sites.size() == 1 else "s"] if not sites.is_empty() else "")
	_empty.text = WAITING_WORDS if _sites.running() else IDLE_WORDS
	_empty.visible = sites.is_empty()
	_sync_rows(sites)
	if not _sites.site(_picked).is_empty():
		_sync_tuner()
	elif not sites.is_empty():
		pick(sites[0]["key"])
	else:
		_picked = ""
		_sync_tuner()


## One row per site, made once and relabelled as counts come in; a new run's sites replace the old rows.
func _sync_rows(sites: Array) -> void:
	for key in _row_of.keys():
		if _sites.site(key).is_empty():
			_row_of[key].queue_free()
			_row_of.erase(key)
	for known in sites:
		var key: String = known["key"]
		if not _row_of.has(key):
			_row_of[key] = _make_row(key)
		_row_of[key].text = row_text(known, _sites.is_tuned(key))
		_row_of[key].tooltip_text = "%s, spawned in %s() at %s" % [known["what"], known["function"], LiveSites.where(known)]


func _make_row(key: String) -> Button:
	var row := Button.new()
	row.theme_type_variation = Look.FLAT
	row.toggle_mode = true
	row.button_group = _group
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.clip_text = true
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.pressed.connect(func() -> void: pick(key))
	_rows.add_child(row)
	return row


func _sync_tuner() -> void:
	var known := _sites.site(_picked) if _sites else {}
	_tuner.visible = not known.is_empty()
	if known.is_empty():
		return
	var live := _sites.running()
	_syncing = true
	for spec in SLIDERS:
		var amount := float(_sites.value(_picked, spec["option"]))
		_sliders[spec["option"]].value = amount
		_sliders[spec["option"]].editable = live
		_values[spec["option"]].text = value_text(spec["unit"], amount)
	_tint.color = _sites.value(_picked, TINT)
	_tint.disabled = not live
	_syncing = false
	_reset.disabled = not live or not _sites.is_tuned(_picked)
	_keep.disabled = not _sites.is_tuned(_picked) or String(known["source"]) == ""
	_site_title.text = known["what"] + ("   " + LiveSites.where(known) if LiveSites.where(known) != "" else "")
	var in_code := code_text(known["code"])
	_code_note.text = ("In code: %s.  " % in_code if in_code != "" else "In code: none of these set.  ") + \
			(NOTE_WORDS if live else "The game stopped; run it again to tune.")
