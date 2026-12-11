@tool
extends Node3D
## Draws a 2D AnvilFX effect (an AnvilFXEffect, kept hidden) in 3D: one quad per layer sprite, each with the 3D twin
## of the sprite's blend shader (3d/add.gdshader and its siblings). Every frame, sync() copies what the 2D players
## decided (frame, place, size, fade, crop, tint, shown) onto the quads, so every timing rule (pieces, layers, sample
## timelines, sustain, trim) stays in one place: the 2D players. AnvilFXEffect3D (effect_3d.gd) owns one of these.

const SHADERS_3D = {   # the 2D layer shader -> its 3D twin
	preload("../add.gdshader"): preload("add.gdshader"),
	preload("../mul.gdshader"): preload("mul.gdshader"),
	preload("../mix.gdshader"): preload("mix.gdshader"),
}
const RECOLOUR_KEYS = ["palette", "palette_size", "recolour"]   # the game palette's uniforms (recolour.gdshaderinc)
const SORT_STEP = 0.001   # m nearer per layer in draw order, so holdouts sort under light at the same spot
const CULL_MARGIN = 1.5   # the cull box's reach past the effect's drawn area: a turned quad's corners reach further

static var _quad_mesh: QuadMesh = null   # one 1x1 quad for every layer; the shader places its corners

var _model: Node2D = null
var _sprites: Array[Sprite2D] = []
var _quads: Array[MeshInstance3D] = []
var _signature := []   # the model's child ids when the quads were built; a rebuilt player changes it


## Mirror `model`, a hidden 2D AnvilFXEffect. The quads are rebuilt whenever its players are.
func follow(model: Node2D) -> void:
	_model = model
	_signature = []


## Copy the 2D players' state onto the quads. `pixel_size`: world units per 2D px. `tint`: the 3D node's modulate.
## `billboard`, `aim` and `pull` go to the shader as they are (billboard.gdshaderinc).
func sync(pixel_size: float, tint: Color, billboard: int, aim: Vector4, pull: float) -> void:
	if _model == null:
		return
	if _model_signature() != _signature:
		_build(pixel_size)
	for i in _sprites.size():
		_sync_quad(_sprites[i], _quads[i], pixel_size, tint, billboard, aim, pull)


## The quads, in draw order (for tests).
func quads() -> Array[MeshInstance3D]:
	return _quads


func _model_signature() -> Array:
	var ids := []
	for child in _model.get_children():
		ids.append(child.get_instance_id())
	return ids


func _build(pixel_size: float) -> void:
	_signature = _model_signature()
	for quad in _quads:
		quad.queue_free()
	_quads.clear()
	_sprites.clear()
	_collect(_model)
	var reach := _reach() * pixel_size * CULL_MARGIN
	for i in _sprites.size():
		var quad := MeshInstance3D.new()
		quad.mesh = _mesh()
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		quad.custom_aabb = AABB(-Vector3.ONE * reach, Vector3.ONE * reach * 2.0)
		quad.sorting_offset = i * SORT_STEP
		quad.material_override = _material_for(_sprites[i])
		add_child(quad)
		_quads.append(quad)


func _collect(node: Node) -> void:
	for child in node.get_children():
		if child is Sprite2D:
			_sprites.append(child)
		_collect(child)


## The farthest the effect draws from its origin, in 2D px.
func _reach() -> float:
	var box: Rect2 = _model.bounds() if _model.has_method("bounds") else Rect2()
	var far := 1.0
	for corner in [box.position, box.end, Vector2(box.position.x, box.end.y), Vector2(box.end.x, box.position.y)]:
		far = maxf(far, (corner as Vector2).length())
	return far


func _material_for(sprite: Sprite2D) -> ShaderMaterial:
	var source := sprite.material as ShaderMaterial
	var material := ShaderMaterial.new()
	material.shader = SHADERS_3D.get(source.shader if source else null, SHADERS_3D[preload("../mix.gdshader")])
	material.set_shader_parameter("sheet", sprite.texture)
	return material


static func _mesh() -> QuadMesh:
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
	return _quad_mesh


func _sync_quad(sprite: Sprite2D, quad: MeshInstance3D, pixel_size: float, tint: Color, billboard: int,
		aim: Vector4, pull: float) -> void:
	var shown := _shown(sprite)
	quad.visible = shown
	if not shown or sprite.texture == null:
		return
	var place := _to_model(sprite)
	var cell := sprite.region_rect.size
	# as Sprite2D draws a flip: the drawn rect turns over its offset corner, the frame stays as it is
	var drawn := Vector2(-cell.x if sprite.flip_h else cell.x, -cell.y if sprite.flip_v else cell.y)
	var corner := place * sprite.offset * pixel_size
	var edge_x := place.basis_xform(Vector2(drawn.x, 0.0)) * pixel_size
	var edge_y := place.basis_xform(Vector2(0.0, drawn.y)) * pixel_size
	var atlas := Vector2(sprite.texture.get_width(), sprite.texture.get_height())
	var region := Rect2(sprite.region_rect.position / atlas, cell / atlas)
	var source := sprite.material as ShaderMaterial
	var material := quad.material_override as ShaderMaterial
	material.set_shader_parameter("region", Vector4(region.position.x, region.position.y, region.size.x, region.size.y))
	material.set_shader_parameter("quad_a", Vector4(corner.x, corner.y, edge_x.x, edge_x.y))
	material.set_shader_parameter("quad_b", edge_y)
	material.set_shader_parameter("aim", aim)
	material.set_shader_parameter("billboard", billboard)
	material.set_shader_parameter("depth_pull", pull)
	material.set_shader_parameter("opacity", source.get_shader_parameter("opacity"))
	material.set_shader_parameter("cut_u", source.get_shader_parameter("cut_u"))
	material.set_shader_parameter("feather_u", source.get_shader_parameter("feather_u"))
	material.set_shader_parameter("physical_clip_enabled", source.get_shader_parameter("physical_clip_enabled"))
	material.set_shader_parameter("physical_min_u", source.get_shader_parameter("physical_min_u"))
	material.set_shader_parameter("physical_max_u", source.get_shader_parameter("physical_max_u"))
	material.set_shader_parameter("tint", _tint(sprite) * tint)
	_sync_recolour(source, material)


## The game palette as the 2D layer has it; set only when it changed (rarely), since this runs every frame.
static func _sync_recolour(source: ShaderMaterial, material: ShaderMaterial) -> void:
	for key in RECOLOUR_KEYS:
		var value = source.get_shader_parameter(key)
		if value != null and material.get_shader_parameter(key) != value:
			material.set_shader_parameter(key, value)


## Whether the sprite draws in the 2D effect (itself and every player above it shown; the model root is hidden).
func _shown(sprite: Sprite2D) -> bool:
	var node: Node = sprite
	while node != _model:
		if not (node as CanvasItem).visible:
			return false
		node = node.get_parent()
	return true


## The sprite's transform in the model's plane (the players' offsets, scales and flips, not the model root's).
func _to_model(sprite: Sprite2D) -> Transform2D:
	var place := sprite.transform
	var node := sprite.get_parent()
	while node != _model:
		place = (node as Node2D).transform * place
		node = node.get_parent()
	return place


## The sprite's tint as the 2D effect draws it: its modulate times every player's above it.
func _tint(sprite: Sprite2D) -> Color:
	var color := sprite.modulate * sprite.self_modulate
	var node := sprite.get_parent()
	while node != _model:
		color *= (node as CanvasItem).modulate
		node = node.get_parent()
	return color
