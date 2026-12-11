extends RefCounted
## AnvilFX.spawn3d() and AnvilFX.warm3d() (anvilfx.gd): the same effects and options as spawn(), as AnvilFXEffect3D
## billboards in a 3D scene. A pack's effect scenes are 2D, so each is turned into a 3D scene once (its effect,
## sheet and every playback and piece setting carried over) and kept, which also gives the pool one scene to reuse
## nodes of.

const Effect3D = preload("effect_3d.gd")
## spawn() options that mean the same in 3D, plus the 3D node's own. The 2D-only ones are split_pieces (pieces are
## 2D nodes) and z_index (3D effects sort by distance).
const OPTIONS = ["attach", "parent", "direction", "rotation", "facing", "scale", "speed", "sustain",
		"sustain_hold", "holdout", "light", "trim_start", "trim_end", "pieces", "layers", "sheet", "loop", "modulate",
		"unscaled", "while_paused", "hit_stop", "shake", "pool", "sound", "on_event", "juice_on", "billboard",
		"pixel_size", "depth_pull"]
## What a 2D effect scene's root carries into its 3D twin.
const CARRIED = ["effect", "sheet", "autoplay", "repeat", "speed_scale", "sustain_seconds", "sustain_hold",
		"holdout_opacity", "light_opacity", "trim_start_ms", "trim_end_ms", "flip_h", "ignore_time_scale",
		"free_when_finished", "pieces", "modulate"]

static var _scenes := {}   # 2D scene key -> its 3D twin, made once


## Options spawn3d() doesn't know, each with why.
static func unknown_options(options: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for key in options:
		if key in OPTIONS:
			continue
		match String(key):
			"z_index":
				out.append("\"z_index\" is 2D only: 3D effects sort by distance (move it nearer with depth_pull)")
			"split_pieces":
				out.append("\"split_pieces\" is 2D only: in 3D use the node's set_piece_*() calls")
			_:
				out.append("unknown option \"%s\". Options: %s" % [key, ", ".join(OPTIONS)])
	return out


## The 3D scene for `scene`: as it is when its root is already 3D, else its 2D effect's 3D twin.
static func scene_3d(scene: PackedScene) -> PackedScene:
	if scene == null:
		return null
	var key := scene.resource_path if scene.resource_path != "" else str(scene.get_instance_id())
	if _scenes.has(key):
		return _scenes[key]
	var made := _twin(scene)
	if made != null:
		_scenes[key] = made
	return made


static func _twin(scene: PackedScene) -> PackedScene:
	var source := scene.instantiate()
	if source is Effect3D:
		source.free()
		return scene
	var node := node_3d(source)
	source.free()
	if node == null:
		return null
	var packed := PackedScene.new()
	packed.pack(node)
	node.free()
	return packed


## A new AnvilFXEffect3D playing what the 2D effect node `source` plays, with its name and settings (null when
## `source` is not an AnvilFXEffect). `source` is left as it is.
static func node_3d(source: Node) -> Effect3D:
	if not source is AnvilFXEffect:
		return null
	var node := Effect3D.new()
	node.name = source.name
	for property in CARRIED:
		node.set(property, source.get(property))
	return node


## Set the 3D-only options and place `node` at `at` (it is in the tree).
static func place(node: Effect3D, at: Vector3, options: Dictionary) -> void:
	node.global_position = at
	if options.has("direction"):
		node.aim = options["direction"] as Vector3
	if options.has("rotation"):
		node.roll = float(options["rotation"])


## Set the 3D node's own options (before it enters the tree).
static func configure(node: Effect3D, options: Dictionary) -> void:
	if options.has("scale"):
		node.scale = Vector3.ONE * float(options["scale"])
	if options.has("billboard"):
		node.billboard = int(options["billboard"])
	if options.has("pixel_size"):
		node.pixel_size = float(options["pixel_size"])
	if options.has("depth_pull"):
		node.depth_pull = float(options["depth_pull"])


## A shake of `px` (the sheets' in-game px, as spawn() takes it) in metres at `node`'s size.
static func shake_metres(node: Effect3D, px: float) -> float:
	return px * node.pixel_size * node.scale.x


## The current Camera3D, for the shake.
static func camera(node: Node) -> Camera3D:
	return node.get_viewport().get_camera_3d() if node.is_inside_tree() else null
