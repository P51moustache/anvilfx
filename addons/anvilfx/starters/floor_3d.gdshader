// The 3D starter scene's floor: the pack's ground colour with a line every `tile` m, unlit so effects read against
// the same dark ground as in the 2D starters.
shader_type spatial;
render_mode unshaded;

uniform vec4 ground : source_color = vec4(0.043, 0.086, 0.149, 1.0);
uniform vec4 line : source_color = vec4(0.114, 0.231, 0.310, 1.0);
uniform float tile = 1.0;
uniform float line_width = 0.025;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 cell = abs(fract(world.xz / tile - 0.5) - 0.5) * tile;
	float on_line = 1.0 - smoothstep(0.0, line_width, min(cell.x, cell.y));
	ALBEDO = mix(ground.rgb, line.rgb, on_line);
}
