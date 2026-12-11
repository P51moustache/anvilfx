class_name AnvilFXBatch
extends Node2D
## Thousands of copies of one effect drawn together on the graphics card: a bullet hell's hits, a swarm's sparks.
## Each copy has its own place, angle, size, tint, speed and frame, but there is no node per copy: every copy is one
## instance of a MultiMesh, one draw per layer of the effect for all of them, and the shader works out each copy's
## frame from the batch clock. Spawning writes 16 numbers; a copy that has ended costs nothing until it is reused.
##
##     var hits := AnvilFX.batch("shell-impact")          # once, e.g. in _ready
##     hits.spawn(hit_point)                              # as often as you like
##     hits.spawn(hit_point, {"direction": normal, "scale": 0.8, "modulate": Color.ORANGE})
##     var flame := fires.spawn(torch, {"frame": randi() % 30})   # a looping effect plays until release(flame)
##
## What a batch leaves out to stay one draw: per-copy signals (finished, frame events, spawn sounds, hit-stop and shake
## timed to an event), pieces and layer overrides, sustain, trims, and copies parented to a moving node (move() one
## instead). Copies draw layer by layer across the whole batch (every copy's holdout, then every copy's light), so
## overlapping copies blend as one crowd. The batch's own modulate, z_index, visibility and transform apply to all.

const Plan = preload("batch_plan.gd")
const SHADERS = {
	"additive": preload("batch_add.gdshader"),
	"multiply": preload("batch_mul.gdshader"),
	"normal": preload("batch_mix.gdshader"),
}
const FLOATS = 16                 # per copy: a 2D transform (8), a color (4), custom data (4)
const COLOR_AT = 8
const CUSTOM_AT = 12              # start ms, speed, released, unused
const SLOT_BITS = 20              # an id is generation << SLOT_BITS | slot, so a stale id can't end a reused slot
const MAX_CAPACITY = 1 << SLOT_BITS
const DEFAULT_CAPACITY = 256      # copies before the first growth; growing doubles it
## The clock goes back to 0 when the batch is idle past this, so float precision in the shader never runs short
## (float32 ms stays finer than a frame for hours; this keeps it far from that).
const REBASE_AFTER_MS = 600000.0
const ALIVE_FOREVER = INF         # a looping copy's end, until released

## Fade or mute dark multiply holdout layers (smoke, soot, scorch) of every copy: 1 as made, 0 hides them.
var holdout_opacity: float = 1.0:
	set(value):
		holdout_opacity = clampf(value, 0.0, 2.0)
		_apply_opacity()
## Fade or boost additive and normal light layers (fire, plasma, glow) of every copy: 1 as made, 0 hides them.
var light_opacity: float = 1.0:
	set(value):
		light_opacity = clampf(value, 0.0, 2.0)
		_apply_opacity()
## Advance in real time, through hit-stops and Engine.time_scale (frame_clock.gd).
var ignore_time_scale: bool = false:
	set(value):
		ignore_time_scale = value
		_clock.unscaled = value

var _plan := {}
var _multimesh := MultiMesh.new()
var _materials: Array[ShaderMaterial] = []
var _clock = preload("../frame_clock.gd").new()
var _now_ms: float = 0.0
var _buffer := PackedFloat32Array()
var _ends := PackedFloat32Array()     # per slot: the batch time its copy ends (0 = free)
var _generations := PackedInt32Array()
var _cursor: int = 0                  # where the next free-slot search starts: copies end about in spawn order
var _used: int = 0                    # slots ever handed out: the instances drawn
var _last_end_ms: float = 0.0         # when every one-shot copy has ended
var _loops_alive: int = 0
var _dirty := false
var _to_local := Transform2D.IDENTITY
var _local_is_global := true


## Build the batch for effect data `data` (effect.json) in folder `dir`; `sheet` picks one sheet. Returns "" or why
## the effect can't be batched. AnvilFX.batch() calls it; call it yourself to batch an effect built in code.
func setup(data: Dictionary, dir: String, sheet: String = "", capacity: int = DEFAULT_CAPACITY) -> String:
	var plan := Plan.build(data, dir, sheet)
	if plan.has("error"):
		return String(plan["error"])
	_plan = plan
	_build_multimesh(clampi(capacity, 1, MAX_CAPACITY))
	_build_layers()
	return ""


func _ready() -> void:
	set_notify_transform(true)


func _enter_tree() -> void:
	_track_transform()
	RenderingServer.frame_pre_draw.connect(_flush)


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_flush)


## Start a copy at global point `at`. Options: rotation (radians), direction (Vector2, as spawn()), scale (float),
## facing (below 0 mirrors it), modulate (Color), speed (1 as made), frame (start this many frames in, so copies
## spawned together don't play in lockstep). Returns the copy's id for move() and release() (-1 if not set up).
func spawn(at: Vector2, options: Dictionary = {}) -> int:
	if _plan.is_empty():
		push_error("AnvilFXBatch.spawn: the batch has no effect; make it with AnvilFX.batch().")
		return -1
	var slot := _free_slot()
	var speed := maxf(0.05, float(options.get("speed", 1.0)))
	var start := _now_ms - float(options.get("frame", 0)) * 1000.0 / maxf(float(_plan["fps"]), 1.0) / speed
	var end := ALIVE_FOREVER if bool(_plan["loops"]) else start + float(_plan["life_ms"]) / speed
	if bool(_plan["loops"]):
		_loops_alive += 1
	else:
		_last_end_ms = maxf(_last_end_ms, end)
	if _ends[slot] == ALIVE_FOREVER:   # only when a full batch reuses a live slot
		_loops_alive -= 1
	_ends[slot] = end
	_generations[slot] = (_generations[slot] + 1) % (1 << (31 - SLOT_BITS))
	_write_transform(slot, _transform(at, options))
	var tint: Color = options.get("modulate", Color.WHITE)
	var at_float := slot * FLOATS
	for i in 4:
		_buffer[at_float + COLOR_AT + i] = tint[i]
	_buffer[at_float + CUSTOM_AT] = start
	_buffer[at_float + CUSTOM_AT + 1] = speed
	_buffer[at_float + CUSTOM_AT + 2] = 0.0
	_dirty = true
	return (_generations[slot] << SLOT_BITS) | slot


## Move a live copy (a bolt in flight, a flame on a moving torch) to global point `at`, turned to `rotation` radians
## when given. Its size, facing and clock stay.
func move(id: int, at: Vector2, rotation_radians: float = NAN) -> void:
	var slot := _live_slot(id)
	if slot < 0:
		return
	var placed := _to_local.affine_inverse() * _read_transform(slot)   # where it is, globally
	if is_nan(rotation_radians):
		placed.origin = at
	else:   # get_scale() would put a mirror on y (turned half a turn), so rebuild the mirror on x as spawn() made it
		var mirror := -1.0 if placed.determinant() < 0.0 else 1.0
		var size := Vector2(placed.x.length() * mirror, placed.y.length())
		placed = Transform2D(rotation_radians, size, 0.0, at)
	_write_transform(slot, placed if _local_is_global else _to_local * placed)
	_dirty = true


## End a copy now: a looping one stops, a one-shot is cut short. A finished or already released id is ignored.
func release(id: int) -> void:
	var slot := _live_slot(id)
	if slot < 0:
		return
	if _ends[slot] == ALIVE_FOREVER:
		_loops_alive -= 1
	_ends[slot] = 0.0
	_buffer[slot * FLOATS + CUSTOM_AT + 2] = 1.0
	_dirty = true


## End every copy.
func clear() -> void:
	for slot in _used:
		_ends[slot] = 0.0
		_buffer[slot * FLOATS + CUSTOM_AT + 2] = 1.0
	_loops_alive = 0
	_last_end_ms = _now_ms
	_dirty = true


## Copies playing now (it counts every slot: for tests and tuning, not every frame).
func alive_count() -> int:
	var count := 0
	for slot in _used:
		if _ends[slot] > _now_ms:
			count += 1
	return count


## Copies the batch has room for before it grows (it doubles, up to MAX_CAPACITY).
func capacity() -> int:
	return _ends.size()


## One pass of the effect in ms at speed 1, and whether it loops.
func life_ms() -> float:
	return float(_plan.get("life_ms", 0.0))


func loops() -> bool:
	return bool(_plan.get("loops", false))


## A copy's instance data as the shader gets it (for tests): {transform, modulate, start_ms, speed, released}, or {}
## for an id that no longer names a copy.
func instance(id: int) -> Dictionary:
	var slot := _slot_of(id)
	if slot < 0:
		return {}
	var base := slot * FLOATS
	return {
		"transform": _read_transform(slot),
		"modulate": Color(_buffer[base + COLOR_AT], _buffer[base + COLOR_AT + 1], _buffer[base + COLOR_AT + 2],
				_buffer[base + COLOR_AT + 3]),
		"start_ms": _buffer[base + CUSTOM_AT],
		"speed": _buffer[base + CUSTOM_AT + 1],
		"released": _buffer[base + CUSTOM_AT + 2] > 0.5,
	}


## The batch clock in ms: what the shader compares each copy's start with.
func now_ms() -> float:
	return _now_ms


## The draw plan (batch_plan.gd) this batch follows, for tests.
func plan() -> Dictionary:
	return _plan


func _process(delta: float) -> void:
	_now_ms += _clock.step(delta) * 1000.0
	if _now_ms > REBASE_AFTER_MS and _loops_alive == 0 and _now_ms >= _last_end_ms:
		_rebase()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_track_transform()


## Send this frame's copies and clock to the graphics card, once, after every script has spawned.
func _flush() -> void:
	if _dirty:
		_dirty = false
		_multimesh.buffer = _buffer
		_multimesh.visible_instance_count = _used
	for material in _materials:
		material.set_shader_parameter("now_ms", _now_ms)


func _rebase() -> void:
	_ends.fill(0.0)
	for slot in _used:
		_buffer[slot * FLOATS + CUSTOM_AT + 2] = 1.0
	_now_ms = 0.0
	_last_end_ms = 0.0
	_dirty = true


## A slot whose copy has ended: the next one round from the last handed out, else a new one past them, else a
## bigger batch.
func _free_slot() -> int:
	var count := _ends.size()
	for i in count:
		var slot := (_cursor + i) % count
		if _ends[slot] <= _now_ms:
			_cursor = (slot + 1) % count
			_used = maxi(_used, slot + 1)
			return slot
	_grow(mini(count * 2, MAX_CAPACITY))
	if _ends.size() == count:
		push_error("AnvilFXBatch: %d copies alive, the most a batch holds; reusing the oldest slot." % count)
		_cursor = (_cursor + 1) % count
		return _cursor
	_cursor = count + 1
	_used = count + 1
	return count


func _live_slot(id: int) -> int:
	var slot := _slot_of(id)
	return slot if slot >= 0 and _ends[slot] > _now_ms else -1


func _slot_of(id: int) -> int:
	var slot := id & (MAX_CAPACITY - 1)
	if id < 0 or slot >= _ends.size() or _generations[slot] != id >> SLOT_BITS:
		return -1
	return slot


func _transform(at: Vector2, options: Dictionary) -> Transform2D:
	var angle := 0.0
	if options.has("direction") and (options["direction"] as Vector2) != Vector2.ZERO:
		angle = (options["direction"] as Vector2).angle()
	elif options.has("rotation"):
		angle = float(options["rotation"])
	var size := float(options.get("scale", 1.0))
	var mirror := -1.0 if float(options.get("facing", 1.0)) < 0.0 else 1.0
	var xf := Transform2D(angle, Vector2(size * mirror, size), 0.0, at)
	return xf if _local_is_global else _to_local * xf


func _read_transform(slot: int) -> Transform2D:
	var base := slot * FLOATS
	return Transform2D(Vector2(_buffer[base], _buffer[base + 4]), Vector2(_buffer[base + 1], _buffer[base + 5]),
			Vector2(_buffer[base + 3], _buffer[base + 7]))


func _write_transform(slot: int, xf: Transform2D) -> void:
	var base := slot * FLOATS
	_buffer[base] = xf.x.x
	_buffer[base + 1] = xf.y.x
	_buffer[base + 3] = xf.origin.x
	_buffer[base + 4] = xf.x.y
	_buffer[base + 5] = xf.y.y
	_buffer[base + 7] = xf.origin.y


func _track_transform() -> void:
	_to_local = get_global_transform().affine_inverse() if is_inside_tree() else Transform2D.IDENTITY
	_local_is_global = _to_local.is_equal_approx(Transform2D.IDENTITY)


func _build_multimesh(capacity: int) -> void:
	_multimesh.transform_format = MultiMesh.TRANSFORM_2D
	_multimesh.use_colors = true
	_multimesh.use_custom_data = true
	_multimesh.mesh = _quad(_plan["bounds"])
	_ends = PackedFloat32Array()
	_generations = PackedInt32Array()
	_buffer = PackedFloat32Array()
	_used = 0
	_cursor = 0
	_grow(capacity)


## Room for `capacity` copies; the copies already playing keep playing.
func _grow(capacity: int) -> void:
	var had := _ends.size()
	if capacity <= had:
		return
	_ends.resize(capacity)
	_generations.resize(capacity)
	_buffer.resize(capacity * FLOATS)
	for slot in range(had, capacity):
		_ends[slot] = 0.0
		_generations[slot] = 0
		_buffer[slot * FLOATS + CUSTOM_AT + 2] = 1.0
	_multimesh.instance_count = capacity
	_dirty = true


## One quad over everywhere any layer draws; the shader places each layer inside it, so culling stays right.
static func _quad(bounds: Rect2) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
			bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## One MultiMeshInstance2D per layer, in draw order, all sharing the copies.
func _build_layers() -> void:
	for child in get_children():
		if child is MultiMeshInstance2D:
			remove_child(child)
			child.queue_free()
	_materials.clear()
	for layer in _plan["layers"]:
		var texture := load(layer["texture"]) as Texture2D
		var material := ShaderMaterial.new()
		material.shader = SHADERS.get(layer["blend"], SHADERS["normal"])
		_set_uniforms(material, layer, texture)
		var drawn := MultiMeshInstance2D.new()
		drawn.name = "%s_%d" % [String(layer["name"]).validate_node_name(), _materials.size()]
		drawn.multimesh = _multimesh
		drawn.texture = texture
		drawn.material = material
		drawn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		drawn.set_meta(&"blend", layer["blend"])
		add_child(drawn)
		_materials.append(material)
	_apply_opacity()


func _set_uniforms(material: ShaderMaterial, layer: Dictionary, texture: Texture2D) -> void:
	var tex_size: Vector2 = Vector2(texture.get_width(), texture.get_height()) if texture else layer["cell"]
	var path := PackedVector3Array()
	for key in layer["path"]:
		path.append(Vector3(key[0], key[1], key[2]))
	var fades := PackedVector2Array()
	for key in layer["opacity"]:
		fades.append(Vector2(key[0], key[1]))
	path.resize(Plan.MAX_KEYS)
	fades.resize(Plan.MAX_KEYS)
	var values := {
		"life_ms": _plan["life_ms"], "effect_loops": _plan["loops"], "origin": layer["origin"],
		"size": layer["size"], "centre": layer["centre"], "centre_scale": layer["scale"],
		"cell_uv": (layer["cell"] as Vector2) / tex_size, "columns": layer["columns"], "frames": layer["frames"],
		"fps": layer["fps"], "from_ms": layer["from_ms"], "to_ms": layer["to_ms"],
		"track_loops": layer["track_loops"], "loop_offset_ms": layer["loop_offset_ms"],
		"hold_last": layer["hold_last"], "flip_v": layer["flip_v"], "path_keys": path,
		"path_count": layer["path"].size(), "opacity_keys": fades, "opacity_count": layer["opacity"].size(),
	}
	for uniform in values:
		material.set_shader_parameter(uniform, values[uniform])


func _apply_opacity() -> void:
	var layers: Array = _plan.get("layers", [])
	for i in mini(_materials.size(), layers.size()):
		var value := holdout_opacity if layers[i]["blend"] == "multiply" else light_opacity
		_materials[i].set_shader_parameter("opacity", value)
