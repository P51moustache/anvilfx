// A multiply (holdout: smoke, soot, scorch) layer of an AnvilFX effect in 3D: billboard.gdshaderinc places it; it
// darkens what is behind like mul.gdshader. The tint only fades it: tinting a shadow would colour the ground.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://addons/anvilfx/3d/billboard.gdshaderinc"

void fragment() {
	vec2 uv = frame_uv(UV);
	vec4 c = texture(sheet, uv);
	ALBEDO = mix(vec3(1.0), c.rgb, layer_strength(uv));
	ALPHA = 1.0;   // the strength is in the colour; some renderers also fade a multiply by alpha
}
