class_name AnvilFX
extends RefCounted
## Effects from game code in one line. Spawn an effect where something happened; it plays, then frees itself.
## An effect made to loop (a flame, an aura, a bolt in flight) keeps looping until you free the node spawn returns.
## Coding agents: read AGENTS.md in this folder; list_effects.gd prints the project's effect ids from the command line.
##
##     AnvilFX.spawn("shell-impact", hit_point)
##     AnvilFX.spawn("pulse-laser/muzzle", $Muzzle.global_position, {"attach": $Muzzle})
##     AnvilFX.spawn("shell-impact", hit_point, {"hit_stop": 0.06, "shake": 6})
##     AnvilFX.spawn("shell-impact", hit_point, {"hit_stop": 0.06, "juice_on": "impact", "on_event": _on_hit_event})
##     AnvilFX.spawn("shell-impact", hit_point, {"holdout": 0.6, "pieces": {"scuff": {"scale": 1.3}}})
##
## An effect is named by its id (its folder name, as the AnvilFX tab's Copy code button writes it), "id/sheet" for
## one sheet of a multi-sheet effect, a res:// path to its .tscn, or a PackedScene. It goes under the current
## scene by default, not under whoever spawned it, so a hit effect outlives the enemy that died. Options:
##
##   attach       Node2D      go under this node and move with it (a muzzle, a hand); `at` is still a global point
##   parent       Node        go under this node instead of the current scene
##   direction    Vector2     point the effect this way (effects are drawn pointing right, +x)
##   rotation     float       or set its global rotation in radians
##   facing       float       below 0 mirrors it (a side-view character facing left); see AnvilFXEffect.flip_h
##   scale        float       size, 1 as made
##   speed        float       playback speed, 1 as made (its speed_scale)
##   sustain      float       extra seconds to hold/loop a one-shot's active middle window before its exit
##   sustain_hold bool        hold a one-shot's middle window until node.release_sustain() is called
##   holdout      float       fade or mute dark multiply holdout layers (smoke, soot, scorch): 1 as made, 0 hides them
##   light        float       fade or boost additive/normal light layers (fire, plasma, glow): 1 as made, 0 hides them
##   trim_start   float       skip this many ms from the start of the effect
##   trim_end     float       cut off this many ms from the end of the effect
##   pieces       Dictionary  per-sheet overrides: {sheet_name: bool or {enabled, offset, scale, speed, delay_ms, opacity, modulate}}
##   layers       Dictionary  per-layer overrides: {layer_name: bool or opacity_float}
##   split_pieces bool        unpack a multi-sheet effect into editable child AnvilFXEffect piece nodes
##   sheet        String      one sheet by name, as "id/sheet" does
##   loop         bool        keep replaying; you free it (spawn returns the node)
##   modulate     Color       tint and fade
##   z_index      int         draw order, absolute (z_as_relative off), so it sits above y-sorted units
##   unscaled     bool        play in real time through hit-stops and slow motion
##   while_paused bool        keep playing when the tree is paused (process_mode Always)
##   hit_stop     float       also freeze the game this many seconds (see hit_stop())
##   shake        float       also shake the current camera by up to this many px (see shake())
##   on_event     Callable    called with the event's name when the effect reaches a named frame, e.g. "impact"
##   juice_on     String      hold hit_stop and shake until this event (e.g. "impact") instead of starting them at once
##   pool         bool        reuse an idle node instead of building a new one, for heavy fire (see below)
##   sound        AudioStream play it from where the effect is, or a Dictionary for jitter and timing (see below)
##
## Live tuning: run the game from the editor and the AnvilFX tab lists each effect as it plays, by the line that
## spawned it; its sliders there (speed, scale, light, holdout, hit_stop, shake, sustain, trims) and Tint (modulate)
## change that line's next spawns (and its effects still playing) at once.
## Nothing is written to your code yet, and a game run without the debugger (an export) skips all of it.
##
## Heavy fire: spawning hundreds of effects a second (a minigun, a swarm's hits) builds and frees a node tree per
## effect. With "pool" the node comes from a pool and goes back to it when its pass ends, so nothing is built or
## freed during play. Fill the pool before the fight with warm(), and end a pooled looping effect with release()
## rather than queue_free(). Don't keep a pooled node after it finishes: the next spawn reuses it.
##
##     AnvilFX.warm(["pulse-laser/muzzle", "shell-impact"], 64)
##     AnvilFX.spawn("pulse-laser/muzzle", $Muzzle.global_position, {"attach": $Muzzle, "pool": true})
##
## 3D games: spawn3d() plays the same effects as camera-facing billboards (AnvilFXEffect3D) at a Vector3, with the
## same options. There `attach` is a Node3D, `direction` a Vector3 (a billboard turns to follow it as the camera sees
## it), `rotation` turns it further in its plane, `shake` moves the current Camera3D by that many of the effect's px
## (in metres at its pixel_size), "sound" plays on AudioStreamPlayer3D voices (heard from the current Camera3D,
## quieter with distance), and z_index and split_pieces don't apply. Its own options: billboard
## (AnvilFXEffect3D.Billboard), pixel_size (m per px) and depth_pull (m). warm3d() fills its pool.
##
##     AnvilFX.spawn3d("shell-impact", hit.position, {"direction": -hit.normal, "shake": 6, "pool": true})
##
## Thousands at once: batch() makes one AnvilFXBatch node that draws every copy of an effect in one go on the graphics
## card, each copy at its own place, angle, size, tint, speed and frame, with no node per copy (a bullet hell's hits,
## a swarm's sparks). Make it once, then spawn on it as often as you like; see effect_batch.gd for what it leaves out.
##
##     var hits := AnvilFX.batch("shell-impact")
##     hits.spawn(hit_point, {"direction": normal, "modulate": Color.ORANGE})
##
## Sound: "sound" plays a positional sound with the effect on a small pool of AudioStreamPlayer2D voices
## (AudioStreamPlayer3D ones for spawn3d). Give the stream alone, or a Dictionary: ± volume_jitter dB and
## ± pitch_jitter share so repeated hits vary, a bus, and "on" to time it to a signal the effect emits instead of its start (see sound_pool.gd for every key).
##
##     AnvilFX.spawn("shell-impact", hit_point, {"sound": preload("res://sfx/thud.ogg")})
##     AnvilFX.spawn("shell-impact", hit_point, {"sound": {"stream": thud, "volume_db": -4.0,
##             "volume_jitter": 2.0, "pitch_jitter": 0.1, "bus": "SFX", "on": "finished"}})
##     AnvilFX.spawn3d("shell-impact", hit.position, {"sound": {"stream": thud, "on": "impact"}})

const Library = preload("dock/library.gd")
const Juice = preload("juice.gd")
const EffectPool = preload("effect_pool.gd")
const PackManifest = preload("pack_manifest.gd")
const Spawn3D = preload("spawn_3d.gd")
const SoundPool = preload("sound_pool.gd")
const LiveLink = preload("live/live_link.gd")
const BATCH_OPTIONS = ["parent", "sheet", "capacity", "holdout", "light", "modulate", "z_index", "unscaled",
		"while_paused"]
const OPTIONS = ["attach", "parent", "direction", "rotation", "facing", "scale", "speed", "sustain",
		"sustain_hold", "holdout", "light", "trim_start", "trim_end", "pieces", "layers", "split_pieces",
		"sheet", "loop", "modulate", "z_index", "unscaled", "while_paused", "hit_stop", "shake", "pool", "sound",
		"on_event", "juice_on"]
const SHAKE_SECONDS = 0.3   # an impact's shake: long enough to feel, short enough not to blur the next hit

static var _entries := {}   # id -> library entry, filled by the first lookup
static var _loaded := false   # _entries is filled (it may stay empty in a project with no packs)
static var _walked := false   # _entries came from walking every folder, not from the pack list
static var _manifest_path := PackManifest.PATH   # tests point this elsewhere


## Play the effect `what` at global point `at`. Returns the effect node (null if `what` isn't found).
static func spawn(what: Variant, at: Vector2, options: Dictionary = {}) -> AnvilFXEffect:
	for key in options:
		if not key in OPTIONS:
			push_error("AnvilFX.spawn: unknown option \"%s\". Options: %s." % [key, ", ".join(OPTIONS)])
	var live := LiveLink.begin(what, options)   # run from the editor: the AnvilFX tab's live tuning
	options = live["options"]
	var scene := _scene(what, String(options.get("sheet", "")))
	if scene == null:
		push_error("AnvilFX.spawn: no effect \"%s\". Ids are effect folder names; see AnvilFX.ids(), or run: godot --headless --path . -s addons/anvilfx/list_effects.gd" % [what])
		return null
	# a split effect changes its own node tree, so it can't be handed back as made
	var pooled := bool(options.get("pool", false)) and not bool(options.get("split_pieces", false))
	var node: AnvilFXEffect = _pool().take(scene) if pooled else scene.instantiate() as AnvilFXEffect
	if node == null:
		push_error("AnvilFX.spawn: %s is not an AnvilFX effect scene." % [what])
		return null
	var reused := node.is_node_ready()
	_configure(node, options, pooled)
	if options.has("scale"):
		node.scale = Vector2.ONE * float(options["scale"])
	if options.has("z_index"):
		node.z_as_relative = false
		node.z_index = int(options["z_index"])
	_enter(node, options, reused)
	if bool(options.get("split_pieces", false)) and node.sheet == "" and node.sheet_names().size() > 1:
		node.unpack_pieces()
	node.global_position = at
	if options.has("direction") and (options["direction"] as Vector2) != Vector2.ZERO:
		node.global_rotation = (options["direction"] as Vector2).angle()
	elif options.has("rotation"):
		node.global_rotation = float(options["rotation"])
	_hook(node, what, options, "AnvilFX.spawn", _juice_up.bind(options))
	LiveLink.track(node, live)
	return node


## The hooks spawn() and spawn3d() share on a started `node` (AnvilFXEffect or AnvilFXEffect3D, same signals):
## on_event, sound, and `juice` (the hit-stop and shake) now or on juice_on's event. `caller` names the call in errors.
static func _hook(node: Node, what: Variant, options: Dictionary, caller: String, juice: Callable) -> void:
	if options.get("on_event") is Callable:
		node.event.connect(options["on_event"])
	if options.has("sound"):
		var sound := SoundPool.settings(options["sound"])
		if not sound.is_empty():
			sounds().attach(node, sound)
	var juice_on := String(options.get("juice_on", ""))
	if juice_on == "":
		juice.call()
	elif juice_on in node.event_names():
		node.event.connect(func(name: String) -> void:
			if name == juice_on:
				juice.call())
	else:
		push_error("%s: \"%s\" has no event \"%s\"; it has: %s." % [caller, what, juice_on, ", ".join(node.event_names())])
		juice.call()


## The hit-stop and shake a spawn asked for, now.
static func _juice_up(options: Dictionary) -> void:
	if options.has("hit_stop"):
		hit_stop(float(options["hit_stop"]))
	if options.has("shake"):
		shake(float(options["shake"]))


## spawn3d()'s hit-stop and shake, now: the shake in metres at `node`'s size, on the current Camera3D.
static func _juice_up_3d(node: AnvilFXEffect3D, options: Dictionary) -> void:
	if options.has("hit_stop"):
		hit_stop(float(options["hit_stop"]))
	if options.has("shake") and is_instance_valid(node):
		shake(Spawn3D.shake_metres(node, float(options["shake"])), SHAKE_SECONDS, Spawn3D.camera(node))


## Play the effect `what` at global point `at` in a 3D scene, as a billboard. Takes what spawn() takes (ids, a
## pack's 2D .tscn, or a PackedScene of either kind) and the same options, with the 3D meanings in the notes above.
## Returns the AnvilFXEffect3D node (null if `what` isn't found).
static func spawn3d(what: Variant, at: Vector3, options: Dictionary = {}) -> AnvilFXEffect3D:
	for problem in Spawn3D.unknown_options(options):
		push_error("AnvilFX.spawn3d: %s." % problem)
	var live := LiveLink.begin(what, options)
	options = live["options"]
	var scene := Spawn3D.scene_3d(_scene(what, String(options.get("sheet", ""))))
	if scene == null:
		push_error("AnvilFX.spawn3d: no effect \"%s\". Ids are effect folder names; see AnvilFX.ids(), or run: godot --headless --path . -s addons/anvilfx/list_effects.gd" % [what])
		return null
	var pooled := bool(options.get("pool", false))
	var node := (_pool().take(scene) if pooled else scene.instantiate()) as AnvilFXEffect3D
	if node == null:
		push_error("AnvilFX.spawn3d: %s is not an AnvilFX effect scene." % [what])
		return null
	var reused := node.is_node_ready()
	_configure(node, options, pooled)
	Spawn3D.configure(node, options)
	_enter(node, options, reused)
	Spawn3D.place(node, at, options)
	_hook(node, what, options, "AnvilFX.spawn3d", _juice_up_3d.bind(node, options))
	LiveLink.track(node, live)
	return node


## A batch for the effect `what` (as spawn() takes it): one node that draws every copy you spawn on it together.
## Options: parent (Node, else the current scene), sheet, capacity (copies before it first grows), holdout, light,
## modulate, z_index (absolute), unscaled, while_paused, with spawn()'s meanings for all copies. Returns null when
## `what` isn't found or a batch can't draw it (the error says why).
static func batch(what: Variant, options: Dictionary = {}) -> AnvilFXBatch:
	for key in options:
		if not key in BATCH_OPTIONS:
			push_error("AnvilFX.batch: unknown option \"%s\". Options: %s." % [key, ", ".join(BATCH_OPTIONS)])
	var scene := _scene(what, String(options.get("sheet", "")))
	var made: Node = scene.instantiate() if scene != null else null
	if not made is AnvilFXEffect or made.effect == null:
		if made:
			made.free()
		push_error("AnvilFX.batch: no effect \"%s\". Ids are effect folder names; see AnvilFX.ids()." % [what])
		return null
	var data: Dictionary = made.effect.data
	var dir: String = made.effect.resource_path.get_base_dir()
	var sheet: String = made.sheet
	made.free()
	var node := AnvilFXBatch.new()
	var problem := node.setup(data, dir, sheet, int(options.get("capacity", AnvilFXBatch.DEFAULT_CAPACITY)))
	if problem != "":
		node.free()
		push_error("AnvilFX.batch: can't batch \"%s\": %s." % [what, problem])
		return null
	node.name = "AnvilFXBatch_%s" % String(dir.get_file() if sheet == "" else "%s_%s" % [dir.get_file(), sheet])
	node.holdout_opacity = float(options.get("holdout", 1.0))
	node.light_opacity = float(options.get("light", 1.0))
	node.modulate = options.get("modulate", Color.WHITE)
	node.ignore_time_scale = bool(options.get("unscaled", false))
	if bool(options.get("while_paused", false)):
		node.process_mode = Node.PROCESS_MODE_ALWAYS
	if options.has("z_index"):
		node.z_as_relative = false
		node.z_index = int(options["z_index"])
	var parent: Node = options.get("parent", _default_parent())
	parent.add_child(node, true)
	return node


## Freeze the game for `seconds` of real time (Engine.time_scale near 0), the beat that makes a hit land. A second
## call while one is on extends it. Effects spawned with "unscaled" keep playing through it.
static func hit_stop(seconds: float, time_scale: float = Juice.DEFAULT_STOP_SCALE) -> void:
	_juice().hit_stop(seconds, time_scale)


## Shake the current Camera2D (or `camera`, a Camera2D or Camera3D) by up to `strength` px, fading over `seconds`.
## It moves the camera's offset (a Camera3D's h_offset and v_offset, where `strength` is in metres) and puts it back
## after.
static func shake(strength: float, seconds: float = SHAKE_SECONDS, camera: Node = null) -> void:
	_juice().shake(strength, seconds, camera)


## Every effect id spawn() knows, with "id/sheet" for each sheet of a multi-sheet effect.
static func ids() -> PackedStringArray:
	_load_entries()
	var out := PackedStringArray()
	for id in _entries:
		out.append(id)
		for sheet in _entries[id]["sheet_scenes"]:
			out.append("%s/%s" % [id, Library._file_id(sheet)])
	return out


## Load these effects now (ids, as spawn() takes them), so the first spawn in play doesn't hitch. With `pooled`,
## also build that many idle nodes of each for spawn(..., {"pool": true}). With no ids it only reads the effect
## list, which the first spawn would otherwise do: call it on a loading screen.
static func warm(names: Array = [], pooled: int = 0) -> void:
	_load_entries()
	for name in names:
		var scene := _scene(name, "")
		if scene != null and pooled > 0:
			_pool().fill(scene, pooled)


## warm() for spawn3d(): load these effects and their 3D twins now, and with `pooled` build that many idle 3D nodes
## of each for spawn3d(..., {"pool": true}).
static func warm3d(names: Array = [], pooled: int = 0) -> void:
	_load_entries()
	for name in names:
		var scene := Spawn3D.scene_3d(_scene(name, ""))
		if scene != null and pooled > 0:
			_pool().fill(scene, pooled)


## End an effect from spawn(): a pooled one goes back to the pool, any other is freed. Use it to stop a looping
## pooled effect (a flame, a beam) when its source stops.
static func release(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if EffectPool.is_pooled(node):
		_pool().release(node)
	else:
		node.queue_free()


## Forget the effect list, after adding or importing effects while the game runs (the editor does it for you).
static func refresh() -> void:
	_entries.clear()
	_loaded = false
	_walked = false


## The scene for `what`: a PackedScene, a res:// path, "id" or "id/sheet".
static func _scene(what: Variant, sheet: String) -> PackedScene:
	if what is PackedScene:
		return what
	var name := String(what)
	if name.begins_with("res://") or name.begins_with("user://"):
		return load(name) as PackedScene if ResourceLoader.exists(name) else null
	var path := scene_path(name, sheet)
	return load(path) as PackedScene if path != "" and ResourceLoader.exists(path) else null


## The .tscn for an id ("id" or "id/sheet"; `sheet` names one too), "" when there's no such effect or sheet.
static func scene_path(name: String, sheet: String = "") -> String:
	_load_entries()
	var id := name.get_slice("/", 0)
	if "/" in name:
		sheet = name.get_slice("/", 1)
	if not _entries.has(id) and not _walked:
		_walk()   # a pack the pack list doesn't name yet (added while the editor was closed)
	if not _entries.has(id):
		return ""
	var entry: Dictionary = _entries[id]
	if sheet == "":
		return entry["scene"]
	for each in entry["sheets"]:
		if Library._file_id(each) == Library._file_id(sheet):
			# a one-sheet effect's own scene is that sheet
			return entry["sheet_scenes"].get(each, entry["scene"])
	return ""


## The effect list from the pack list the editor keeps (pack_manifest.gd); a walk of res:// when there is none.
static func _load_entries() -> void:
	if _loaded:
		return
	_loaded = true
	var packs = PackManifest.read(_manifest_path)
	if packs == null:
		_walk()
	else:
		_add_entries(Library.from_indexes(packs))


static func _walk() -> void:
	_walked = true
	_add_entries(Library.scan())


static func _add_entries(entries: Array) -> void:
	for entry in entries:
		if not _entries.has(entry["id"]):   # an effect a bundle and a pack both hold is the same files
			_entries[entry["id"]] = entry


## The options spawn() and spawn3d() share, on an AnvilFXEffect or AnvilFXEffect3D (same names on both).
static func _configure(node: Node, options: Dictionary, pooled: bool) -> void:
	# a pooled node goes back to the pool instead of being freed
	node.free_when_finished = not bool(options.get("loop", false)) and not pooled
	if bool(options.get("loop", false)):
		node.repeat = AnvilFXEffect.Repeat.LOOP
	if float(options.get("facing", 1.0)) < 0.0:
		node.flip_h = true
	if options.has("speed"):
		node.speed_scale = float(options["speed"])
	if options.has("sustain"):
		node.sustain_seconds = float(options["sustain"])
	if bool(options.get("sustain_hold", false)):
		node.sustain_hold = true
	if options.has("holdout"):
		node.holdout_opacity = float(options["holdout"])
	if options.has("light"):
		node.light_opacity = float(options["light"])
	if options.has("trim_start"):
		node.trim_start_ms = float(options["trim_start"])
	if options.has("trim_end"):
		node.trim_end_ms = float(options["trim_end"])
	if options.has("pieces") and options["pieces"] is Dictionary:
		for sheet_name in options["pieces"]:
			var cfg = options["pieces"][sheet_name]
			if cfg is bool:
				node.set_piece_enabled(String(sheet_name), cfg)
			elif cfg is Dictionary:
				for k in cfg:
					node.set_piece_property(String(sheet_name), String(k), cfg[k])
	if options.has("layers") and options["layers"] is Dictionary:
		for layer_name in options["layers"]:
			var lval = options["layers"][layer_name]
			if lval is bool:
				node.set_layer_enabled(String(layer_name), lval)
			elif lval is float or lval is int:
				node.set_layer_opacity(String(layer_name), float(lval))
	if options.has("modulate"):
		node.modulate = options["modulate"]
	node.ignore_time_scale = bool(options.get("unscaled", false))
	if bool(options.get("while_paused", false)):
		node.process_mode = Node.PROCESS_MODE_ALWAYS


## Put a configured node under its parent and start it.
static func _enter(node: Node, options: Dictionary, reused: bool) -> void:
	var parent: Node = options.get("attach", options.get("parent", _default_parent()))
	parent.add_child(node)
	if reused and node.autoplay:   # _ready (and its autoplay) ran on the node's first spawn only
		node.play()


static func _default_parent() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.current_scene if tree.current_scene else tree.root


static func _pool() -> Node:
	return EffectPool.of(Engine.get_main_loop() as SceneTree)


## The node that plays spawn sounds (its voice_count() is for tuning). Mute it with its bus, or the Master bus.
static func sounds() -> Node:
	return SoundPool.of(Engine.get_main_loop() as SceneTree)


static func _juice() -> Node:
	return Juice.of(Engine.get_main_loop() as SceneTree)
