// One layer quad of an AnvilFX effect in 3D (effect_3d.gd). The quad is placed in the effect's own 2D plane (x
// right, y down, in world units), then that plane is stood up in the world: facing the camera (billboard 1),
// upright and turning only about the world's up axis (2), or fixed in the node's XY plane (0). `aim` turns the
// effect in that plane to point along a world direction (xyz), plus `aim.w` radians; effects are drawn pointing +x.
// The fragment part matches the 2D shaders (add.gdshader and its siblings): `opacity`, a feathered cut at `cut_u`
// for trail strips, and `tint` (the node's modulate).

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);   // atlas UV of the frame: x, y, w, h
uniform vec4 quad_a = vec4(-0.5, -0.5, 1.0, 0.0); // xy: the quad's top-left corner, zw: its x edge (plane units)
uniform vec2 quad_b = vec2(0.0, 1.0);             // its y edge
uniform vec4 aim = vec4(0.0);
uniform int billboard = 1;
uniform float depth_pull = 0.0;   // m: drawn this much nearer the camera, on the same spot of the screen
uniform float opacity = 1.0;
uniform float cut_u = -1.0;
uniform float feather_u = 0.0001;
uniform bool physical_clip_enabled = false;   // the 2D shaders' hard cut to [physical_min_u, physical_max_u)
uniform float physical_min_u = 0.0;
uniform float physical_max_u = 1.0;
uniform vec4 tint : source_color = vec4(1.0);

const float AXIS_EPSILON = 0.0001;   // a direction shorter than this has no angle
const float NEAREST = 0.05;          // m: depth_pull never brings a corner closer than this to the camera

void vertex() {
	vec2 p = quad_a.xy + UV.x * quad_a.zw + UV.y * quad_b;
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 right = MODEL_MATRIX[0].xyz;
	vec3 up = MODEL_MATRIX[1].xyz;
	if (billboard == 1) {
		float size = length(MODEL_MATRIX[0].xyz);
		right = INV_VIEW_MATRIX[0].xyz * size;
		up = INV_VIEW_MATRIX[1].xyz * size;
	} else if (billboard == 2) {
		float size = length(MODEL_MATRIX[0].xyz);
		vec3 to_camera = INV_VIEW_MATRIX[3].xyz - origin;
		to_camera.y = 0.0;
		if (length(to_camera) < AXIS_EPSILON) {
			to_camera = vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z);   // camera straight above
		}
		right = normalize(cross(vec3(0.0, 1.0, 0.0), to_camera)) * size;
		up = vec3(0.0, size, 0.0);
	}
	float angle = aim.w;
	if (length(aim.xyz) > AXIS_EPSILON) {
		angle += atan(dot(aim.xyz, normalize(up)), dot(aim.xyz, normalize(right)));
	}
	vec2 turned = vec2(p.x * cos(angle) + p.y * sin(angle), p.x * sin(angle) - p.y * cos(angle));   // y down -> up
	vec3 world = origin + right * turned.x + up * turned.y;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	float distance = length(VERTEX);   // along its own view ray, so only the depth changes
	VERTEX *= max(distance - depth_pull, NEAREST) / max(distance, NEAREST);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

vec2 frame_uv(vec2 uv) {
	return region.xy + uv * region.zw;
}

// 0..1: how much of the layer shows at atlas `uv` (the cut, opacity and the tint's alpha).
float layer_strength(vec2 uv) {
	if (physical_clip_enabled && (uv.x < physical_min_u || uv.x >= physical_max_u)) {
		return 0.0;   // nothing added, mixed or multiplied there, as a discard in 2D
	}
	return clamp((uv.x - cut_u) / feather_u, 0.0, 1.0) * opacity * tint.a;
}
