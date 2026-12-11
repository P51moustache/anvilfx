@tool
@icon("res://addons/anvilfx/icon.svg")
class_name AnvilFXEffect3D
extends Node3D
## An AnvilFX effect in a 3D game: the same effect.json sheets as AnvilFXEffect, drawn on quads that face the camera
## (billboards), each layer with its blend (multiply holdouts darken what is behind, additive light adds on top).
## Add an AnvilFXEffect3D node and pick an effect.json, or spawn one from code:
##
##     AnvilFX.spawn3d("shell-impact", hit_point)
##     AnvilFX.spawn3d("pulse-laser/hit", contact, {"direction": velocity, "scale": 1.5})
##
## The node's origin is the sheet's pivot (a contact point, a muzzle), as in 2D. `pixel_size` sets how big a sheet's
## in-game px is in the world. `aim` points the effect along a world direction (effects are drawn pointing +x): a
## billboard turns in the screen plane to follow it as the camera sees it. Scale the node evenly to resize it.
##
## Playback, pieces and layers work exactly as on AnvilFXEffect: a hidden AnvilFXEffect plays the effect and this
## node draws it in 3D (3d/layer_quads.gd), so both always agree.

## Emitted when a one-pass effect ends (never for one that repeats).
signal finished
## Emitted when playback reaches a frame the effect.json names ("impact"), as AnvilFXEffect.event: following speed,
## trims, piece delays and every replay. event_frames() lists them.
signal event(name: String)

## FACE_CAMERA: the effect always faces the camera (bursts, flashes, smoke). UPRIGHT: it stands up and turns only
## about the world's up axis (a flame, a beam of light from the ground). FIXED: it lies in the node's own XY plane;
## rotate the node to lay it on the floor or a wall (a scorch mark, a shockwave ring seen from above).
enum Billboard { FIXED, FACE_CAMERA, UPRIGHT }

const Effect2D = preload("effect.gd")
const LayerQuads = preload("3d/layer_quads.gd")
const TrialMark = preload("trial_mark.gd")
## m per in-game px. Packs are painted for units about 50-60 px across; at 0.02 such a unit is about 1.1 m, a
## person-sized 3D character, so a 64 px impact is 1.28 m across.
const DEFAULT_PIXEL_SIZE = 0.02
const AUTO_PULL = -1.0   # depth_pull: as far as the effect reaches below its origin
const AFTER_PLAYERS = 1           # process after the 2D players (priority 0) so each frame shows that frame's state

var _trial_label: Label3D = null
var _model: Effect2D = Effect2D.new()   # plays the effect, hidden; first, so the exports below can reach it
var _quads: LayerQuads = LayerQuads.new()

## The effect's effect.json, in its pack folder.
@export var effect: JSON:
	set(value):
		_model.effect = value
		notify_property_list_changed()
		update_configuration_warnings()
	get:
		return _model.effect
## One sheet of the effect, by name. Empty plays the whole effect (every sheet, timed as in the pack's preview).
@export var sheet: String = "":
	set(value):
		_model.sheet = value
		notify_property_list_changed()
		update_configuration_warnings()
	get:
		return _model.sheet
## Start playing when the node enters the scene tree.
@export var autoplay: bool = true:
	set(value):
		_model.autoplay = value
	get:
		return _model.autoplay
@export var repeat: Effect2D.Repeat = Effect2D.Repeat.AS_MADE:
	set(value):
		_model.repeat = value
	get:
		return _model.repeat
## Playback speed, 1 as made (see AnvilFXEffect.speed_scale).
@export_range(0.05, 4.0, 0.05, "or_greater") var speed_scale: float = 1.0:
	set(value):
		_model.speed_scale = value
	get:
		return _model.speed_scale
## Extra seconds to hold/loop the effect's active middle window (`sustainMs`) before playing its natural exit.
@export_range(0.0, 30.0, 0.1, "or_greater") var sustain_seconds: float = 0.0:
	set(value):
		_model.sustain_seconds = value
	get:
		return _model.sustain_seconds
## Hold/loop the effect's active middle window (`sustainMs`) indefinitely until `release_sustain()` is called.
@export var sustain_hold: bool = false:
	set(value):
		_model.sustain_hold = value
	get:
		return _model.sustain_hold
@export_group("Layers & Timing")
## Fade or mute dark multiply holdout layers (smoke, soot, scorch, shadow): 1 as made, 0 hides them.
@export_range(0.0, 1.0, 0.05) var holdout_opacity: float = 1.0:
	set(value):
		_model.holdout_opacity = value
	get:
		return _model.holdout_opacity
## Fade or boost additive/normal light layers (fire, plasma, glow, sparks): 1 as made, 0 hides them, >1 boosts glow.
@export_range(0.0, 2.0, 0.05, "or_greater") var light_opacity: float = 1.0:
	set(value):
		_model.light_opacity = value
	get:
		return _model.light_opacity
## Skip this many ms from the start of the effect (e.g. skip a windup or implosion phase).
@export_range(0.0, 5000.0, 10.0, "or_greater", "suffix:ms") var trim_start_ms: float = 0.0:
	set(value):
		_model.trim_start_ms = value
	get:
		return _model.trim_start_ms
## Cut off this many ms from the end of the effect (e.g. shorten a lingering smoke tail).
@export_range(0.0, 5000.0, 10.0, "or_greater", "suffix:ms") var trim_end_ms: float = 0.0:
	set(value):
		_model.trim_end_ms = value
	get:
		return _model.trim_end_ms
@export_group("3D")
@export var billboard: Billboard = Billboard.FACE_CAMERA
## World units per in-game px of the sheets.
@export_range(0.0001, 1.0, 0.0001, "or_greater", "suffix:m") var pixel_size: float = DEFAULT_PIXEL_SIZE
## Point the effect along this world direction (zero: as drawn, pointing right). A billboard follows it as the
## camera sees it, so a hit sprays back along a bolt's path from any view.
@export var aim: Vector3 = Vector3.ZERO
## Turn the effect in its plane by this much more, after `aim`.
@export_range(-180.0, 180.0, 0.1, "radians_as_degrees") var roll: float = 0.0
## Draw the effect this many m nearer the camera than it is, on the same spot of the screen, so the floor or the
## unit it hits doesn't cut through it. -1: as far as the effect reaches below its origin, which keeps a ground hit
## whole. 0 draws it exactly where it is.
@export_range(-1.0, 5.0, 0.01, "or_greater", "suffix:m") var depth_pull: float = AUTO_PULL
## Tint and fade (a multiply holdout only fades).
@export var modulate: Color = Color.WHITE
@export_group("")
## Recolour the effect toward the game's palette (AnvilFXEffect.match_game_colours). Off plays it as made.
@export var match_game_colours: bool = true:
	set(value):
		_model.match_game_colours = value
	get:
		return _model.match_game_colours
## Mirror the effect left to right around its origin, for a character facing left.
@export var flip_h: bool = false:
	set(value):
		_model.flip_h = value
	get:
		return _model.flip_h
## Play in real time, ignoring Engine.time_scale: the effect keeps moving through a hit-stop or slow motion.
@export var ignore_time_scale: bool = false:
	set(value):
		_model.ignore_time_scale = value
	get:
		return _model.ignore_time_scale
## Free this node when a one-pass effect ends (never in the editor).
@export var free_when_finished: bool = false
## Animate in the editor viewport. Off shows a still frame.
@export var preview_in_editor: bool = true:
	set(value):
		_model.preview_in_editor = value
	get:
		return _model.preview_in_editor
## Per-piece (sheet) overrides, as AnvilFXEffect.pieces. Edited in the Inspector under Pieces.
@export var pieces: Dictionary = {}:
	set(value):
		_model.pieces = value
	get:
		return _model.pieces

## The editor replays an effect when it ends, so it keeps reading in the viewport.
var editor_replay: bool = true:
	set(value):
		_model.editor_replay = value
	get:
		return _model.editor_replay
## A trial effect (is_trial()) wears the "AnvilFX trial" mark under it; the dock's small cards turn it off.
var show_trial_mark: bool = true:
	set(value):
		_model.show_trial_mark = value
	get:
		return _model.show_trial_mark


func _init() -> void:
	process_priority = AFTER_PLAYERS
	_model.visible = false   # a CanvasItem under a 3D node would draw on the screen's canvas
	_model.finished.connect(_on_model_finished)
	_model.event.connect(event.emit)
	add_child(_model, false, INTERNAL_MODE_BACK)
	_quads.follow(_model)
	add_child(_quads, false, INTERNAL_MODE_BACK)


func _ready() -> void:
	_sync()


func _process(_delta: float) -> void:
	_sync()


## Play from the start.
func play() -> void:
	_model.play()


## Stop and hide.
func stop() -> void:
	_model.stop()


func is_playing() -> bool:
	return _model.is_playing()


## Hold the frame showing; resume() carries on from it, play() starts over.
func pause() -> void:
	_model.pause()


## Carry on after pause() or seek_frame(); starts over if the effect had ended.
func resume() -> void:
	_model.resume()


## Frames in one pass: the sheet's, or the sample timeline's for a whole multi-sheet effect.
func frame_count() -> int:
	return _model.frame_count()


func current_frame() -> int:
	return _model.current_frame()


## Hold frame `index` (wrapping), for stepping through the effect.
func seek_frame(index: int) -> void:
	_model.seek_frame(index)
	_sync()


## End a held middle window now and play the exit (see AnvilFXEffect.release_sustain()).
func release_sustain() -> void:
	_model.release_sustain()


## The frame rate the effect was painted for (see AnvilFXEffect.authored_fps()).
func authored_fps() -> float:
	return _model.authored_fps()


## The events one pass fires, [{"name", "frame"}] (see AnvilFXEffect.event_frames()).
func event_frames() -> Array[Dictionary]:
	return _model.event_frames()


## The names of the events the chosen effect (or sheet) can fire, from its effect.json.
func event_names() -> PackedStringArray:
	return _model.event_names()


func sheet_names() -> PackedStringArray:
	return _model.sheet_names()


func layer_names() -> PackedStringArray:
	return _model.layer_names()


func set_layer_enabled(layer_name: String, enabled: bool) -> void:
	_model.set_layer_enabled(layer_name, enabled)


func is_layer_enabled(layer_name: String) -> bool:
	return _model.is_layer_enabled(layer_name)


func set_layer_opacity(layer_name: String, value: float) -> void:
	_model.set_layer_opacity(layer_name, value)


func get_layer_opacity(layer_name: String) -> float:
	return _model.get_layer_opacity(layer_name)


func has_layer_overrides() -> bool:
	return _model.has_layer_overrides()


func reset_layers() -> void:
	_model.reset_layers()


## Set one property (`enabled`, `offset`, `scale`, `speed`, `delay_ms`, `opacity`, `modulate`) on a sheet piece.
## Offsets are in the sheet's in-game px, as in 2D.
func set_piece_property(sheet_name: String, key: String, value: Variant) -> void:
	_model.set_piece_property(sheet_name, key, value)


func get_piece_property(sheet_name: String, key: String) -> Variant:
	return _model.get_piece_property(sheet_name, key)


func set_piece_enabled(sheet_name: String, enabled: bool) -> void:
	_model.set_piece_enabled(sheet_name, enabled)


func is_piece_enabled(sheet_name: String) -> bool:
	return _model.is_piece_enabled(sheet_name)


func reset_pieces() -> void:
	_model.reset_pieces()


## The drawn area around the origin in the effect's plane, in world units before the node's own scale (x right,
## y down, as the sheets are drawn).
func bounds() -> Rect2:
	var box: Rect2 = _model.bounds()
	return Rect2(box.position * pixel_size, box.size * pixel_size)


## The layer quads, in draw order (for tests and tools).
func layer_quads() -> Array[MeshInstance3D]:
	return _quads.quads()


func _sync() -> void:
	if is_visible_in_tree():
		_quads.sync(pixel_size, modulate, billboard, Vector4(aim.x, aim.y, aim.z, roll), _pull())
		_sync_trial_mark()


## A paid pack's low-resolution trial copy (addons/anvilfx/trials/), which wears the "AnvilFX trial" mark.
func is_trial() -> bool:
	return _model.is_trial()


## The trial mark: camera-facing words under the effect, as in 2D.
func _sync_trial_mark() -> void:
	var wanted := _model.show_trial_mark and is_trial()
	if wanted and _trial_label == null:
		_trial_label = TrialMark.label_3d(pixel_size)
		add_child(_trial_label, false, INTERNAL_MODE_BACK)
	if _trial_label:
		_trial_label.visible = wanted
		_trial_label.pixel_size = pixel_size
		_trial_label.position = Vector3(0.0, -(bounds().end.y + TrialMark.GAP * pixel_size), 0.0)


## depth_pull in world units: the effect's reach below its origin for AUTO_PULL, scaled with the node.
func _pull() -> float:
	if depth_pull >= 0.0:
		return depth_pull
	return maxf(0.0, bounds().end.y) * global_basis.get_scale().x


func _on_model_finished() -> void:
	finished.emit()
	if free_when_finished and not Engine.is_editor_hint():
		queue_free()


# The Inspector's Pieces group is the 2D effect's own.
func _get_property_list() -> Array[Dictionary]:
	return _model._get_property_list()


func _get(property: StringName) -> Variant:
	return _model._get(property)


func _set(property: StringName, value: Variant) -> bool:
	return _model._set(property, value)


func _property_can_revert(property: StringName) -> bool:
	return _model._property_can_revert(property)


func _property_get_revert(property: StringName) -> Variant:
	return _model._property_get_revert(property)


func _validate_property(property: Dictionary) -> void:
	_model._validate_property(property)


func _get_configuration_warnings() -> PackedStringArray:
	return _model._get_configuration_warnings()
