// A batched effect's normal (alpha-blended) layer: as ../mix.gdshader, for every copy at once (batch.gdshaderinc).
shader_type canvas_item;
render_mode blend_mix;

#include "batch.gdshaderinc"

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(c.rgb * tint.rgb, c.a * fade * tint.a);
}
