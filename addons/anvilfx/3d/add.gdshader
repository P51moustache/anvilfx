// An additive (light) layer of an AnvilFX effect in 3D: billboard.gdshaderinc places it; it adds like add.gdshader.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://addons/anvilfx/3d/billboard.gdshaderinc"
#define RECOLOUR_LINEAR
#include "res://addons/anvilfx/recolour.gdshaderinc"

void fragment() {
	vec2 uv = frame_uv(UV);
	vec4 c = texture(sheet, uv);
	ALBEDO = recolour_rgb(c.rgb) * tint.rgb * layer_strength(uv);
	ALPHA = c.a;
}
