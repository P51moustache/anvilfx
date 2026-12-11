extends Node
## Plays the sound an effect was spawned with: AnvilFX.spawn(..., {"sound": ...}) on AudioStreamPlayer2D voices,
## AnvilFX.spawn3d() on AudioStreamPlayer3D voices (heard from the current Camera3D, fading with distance). A few
## voices of each kind are kept here and reused, so a burst of hits builds no nodes; past MAX_VOICES of a kind the
## one that started longest ago is cut off for the new one. AnvilFX.spawn() puts one of these under the tree's root
## the first time, so 3D voices play in the root viewport's world (the usual one game scene).
##
## The "sound" option is an AudioStream, or a Dictionary for more control:
##
##     {"stream": AudioStream, "volume_db": 0.0, "pitch": 1.0, "volume_jitter": 0.0, "pitch_jitter": 0.0,
##      "bus": "Master", "on": "start"}
##
## volume_jitter is ± dB and pitch_jitter ± a share of the pitch (0.1 plays at 0.9..1.1), picked fresh per play, so
## repeated hits don't sound like one sample on a loop. `on` is "start" (as the effect starts) or the name of a
## signal the effect emits ("finished"), or of an event its effect.json names ("impact": AnvilFXEffect.event, every
## time it fires); it plays from where the effect is then.

const RootNode = preload("root_node.gd")
const NODE_NAME = "AnvilFXSound"
## Voices playing at once. Sixteen overlapping copies of one hit already read as a wall of sound; more only costs.
const MAX_VOICES = 16
const MIN_PITCH = 0.01   # AudioStreamPlayer2D/3D refuse a pitch_scale of 0 or below
const ON_START = "start"
const KEYS = ["stream", "volume_db", "pitch", "volume_jitter", "pitch_jitter", "bus", "on"]
const DEFAULTS = {"stream": null, "volume_db": 0.0, "pitch": 1.0, "volume_jitter": 0.0, "pitch_jitter": 0.0,
		"bus": &"Master", "on": ON_START}

## Per kind of voice (false: 2D, true: 3D): {"voices": [], "started": [], "started_frame": []}. "started" is the
## play count when each voice last started, so the oldest is the lowest; "started_frame" the process frame it last
## started on (a voice is busy from then, before it sounds).
var _banks := {false: _bank(), true: _bank()}
var _plays: int = 0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = NODE_NAME
	_rng.randomize()


## The sound node under `tree`'s root, made (and added at the end of the frame) the first time.
static func of(tree: SceneTree) -> Node:
	return RootNode.of(tree, NODE_NAME, "res://addons/anvilfx/sound_pool.gd")


## The "sound" option as a full settings Dictionary (DEFAULTS filled in), or {} with an error when it is unusable.
static func settings(spec: Variant) -> Dictionary:
	var out := DEFAULTS.duplicate()
	if spec is AudioStream:
		out["stream"] = spec
		return out
	if not spec is Dictionary:
		push_error("AnvilFX.spawn: \"sound\" takes an AudioStream or a Dictionary, not %s." % [type_string(typeof(spec))])
		return {}
	for key in spec:
		if not key in KEYS:
			push_error("AnvilFX.spawn: unknown sound key \"%s\". Keys: %s." % [key, ", ".join(KEYS)])
		else:
			out[key] = spec[key]
	if not out["stream"] is AudioStream:
		push_error("AnvilFX.spawn: \"sound\" needs an AudioStream in \"stream\".")
		return {}
	return out


## `base` moved by up to ± `spread`, with `roll` in -1..1 (pure, so tests pick the roll).
static func jitter(base: float, spread: float, roll: float) -> float:
	return base + absf(spread) * clampf(roll, -1.0, 1.0)


## Play `effect`'s sound now, or when it emits the signal named in `sound["on"]` (from settings()).
## `effect` is an AnvilFXEffect (2D voices) or an AnvilFXEffect3D (3D voices).
func attach(effect: Node, sound: Dictionary) -> void:
	var on := String(sound["on"])
	if on == ON_START:
		play(sound, effect.global_position)
		return
	if not effect.has_signal(on):
		if effect.has_method("event_names") and on in effect.event_names():
			# every time it fires (a looping effect's impact each loop); the pool drops this on release
			effect.connect("event", _on_named_event.bind(on, effect, sound))
			return
		push_warning("AnvilFX.spawn: the effect has no \"%s\" signal or event; its sound plays at the start." % on)
		play(sound, effect.global_position)
		return
	# one-shot, so a pooled node's next user starts clean; the pool drops it too if the event never came
	effect.connect(on, _on_event.bind(effect, sound), CONNECT_ONE_SHOT)


## Play `sound` (from settings()) at global point `at` on a free voice, with its jitter rolled now: an
## AudioStreamPlayer2D for a Vector2, an AudioStreamPlayer3D for a Vector3.
func play(sound: Dictionary, at: Variant) -> Node:
	var bank: Dictionary = _banks[at is Vector3]
	var index := _free_voice(bank, at is Vector3)
	var voice: Node = bank["voices"][index]
	voice.stop()
	_plays += 1
	bank["started"][index] = _plays
	bank["started_frame"][index] = Engine.get_process_frames()
	voice.stream = sound["stream"]
	voice.bus = StringName(sound["bus"])
	voice.volume_db = jitter(float(sound["volume_db"]), float(sound["volume_jitter"]), _rng.randf_range(-1.0, 1.0))
	var pitch := float(sound["pitch"]) * jitter(1.0, float(sound["pitch_jitter"]), _rng.randf_range(-1.0, 1.0))
	voice.pitch_scale = maxf(pitch, MIN_PITCH)
	voice.global_position = at
	if is_inside_tree():
		voice.play()
	else:   # the first spawn lands before this node's deferred add; start it once it's in the tree
		voice.play.call_deferred()
	return voice


## Voices made so far (for tests and tuning): the 2D ones, or with `three_d` the 3D ones.
func voice_count(three_d: bool = false) -> int:
	return _banks[three_d]["voices"].size()


static func _bank() -> Dictionary:
	return {"voices": [], "started": [], "started_frame": []}


## The index in `bank` of a quiet voice; a new one while under MAX_VOICES; else the one that started longest ago.
func _free_voice(bank: Dictionary, three_d: bool) -> int:
	var voices: Array = bank["voices"]
	var started: Array = bank["started"]
	var frame := Engine.get_process_frames()
	for i in voices.size():
		if not voices[i].playing and bank["started_frame"][i] != frame:
			return i
	if voices.size() < MAX_VOICES:
		var made: Node = AudioStreamPlayer3D.new() if three_d else AudioStreamPlayer2D.new()
		add_child(made)
		voices.append(made)
		started.append(0)
		bank["started_frame"].append(-1)
		return voices.size() - 1
	var oldest := 0
	for i in voices.size():
		if started[i] < started[oldest]:
			oldest = i
	return oldest


func _on_event(effect: Node, sound: Dictionary) -> void:
	if is_instance_valid(effect):
		play(sound, effect.global_position)


func _on_named_event(name: String, wanted: String, effect: Node, sound: Dictionary) -> void:
	if name == wanted:
		_on_event(effect, sound)
