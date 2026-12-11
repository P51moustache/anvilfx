// A batched effect's multiply holdout layer: as ../mul.gdshader (it only fades; a tinted shadow would colour the
// ground), for every copy at once (batch.gdshaderinc).
shader_type canvas_item;
render_mode blend_mul;

#include "batch.gdshaderinc"

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float k = fade * tint.a;
	COLOR = vec4(mix(vec3(1.0), c.rgb, k), c.a);
}
