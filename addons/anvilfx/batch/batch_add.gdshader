// A batched effect's additive light layer: as ../add.gdshader, for every copy at once (batch.gdshaderinc).
shader_type canvas_item;
render_mode blend_add;

#include "batch.gdshaderinc"

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float k = fade * tint.a;
	COLOR = vec4(c.rgb * tint.rgb * k, c.a);
}
