// Every copy of one layer of a batched effect, drawn from one MultiMesh (see effect_batch.gd). Each instance carries
// its place, angle and scale (its transform), its tint (its color) and its clock in INSTANCE_CUSTOM: x = the batch
// time it started (ms), y = its speed, z = 1 once released. The shader works out which frame of the sheet it shows
// now, where the layer's quad sits (a track's path moves it) and how faded it is (a track's opacity curve), the same
// sums as batch_plan.gd's frame_at() and rect_at(); a copy that shows nothing collapses to a point and draws nothing.

const int MAX_KEYS = 8;   // batch_plan.gd MAX_KEYS

uniform float now_ms = 0.0;          // the batch clock
uniform float life_ms = 1000.0;      // one pass of the effect
uniform bool effect_loops = false;   // the effect replays until released
uniform vec2 origin = vec2(0.0);     // the quad's top-left with the layer centred at the effect origin, px
uniform vec2 size = vec2(64.0);      // the quad's size, px
uniform vec2 centre = vec2(0.0);     // the track's centre in sample px (0 for a lone sheet)
uniform float centre_scale = 1.0;    // sample px to effect px
uniform vec2 cell_uv = vec2(1.0);    // one cell of the sheet, in UV
uniform int columns = 1;
uniform int frames = 1;
uniform float fps = 60.0;
uniform float from_ms = 0.0;         // the layer shows from here...
uniform float to_ms = 1000.0;        // ...to here (exclusive)
uniform bool track_loops = false;
uniform float loop_offset_ms = 0.0;
uniform bool hold_last = false;      // a one-shot track holds its last frame to the end of its window
uniform bool flip_v = false;
uniform float opacity = 1.0;         // the batch's holdout or light fade
uniform vec3 path_keys[MAX_KEYS];    // (ms, x, y) in sample px
uniform int path_count = 0;
uniform vec2 opacity_keys[MAX_KEYS]; // (ms, opacity)
uniform int opacity_count = 0;

varying vec4 tint;
varying float fade;

vec2 path_at(float ms) {
	if (ms <= path_keys[0].x) {
		return path_keys[0].yz;
	}
	for (int k = 1; k < MAX_KEYS; k++) {
		if (k >= path_count) {
			break;
		}
		if (ms <= path_keys[k].x) {
			float span = path_keys[k].x - path_keys[k - 1].x;
			return span <= 0.0 ? path_keys[k].yz : mix(path_keys[k - 1].yz, path_keys[k].yz, (ms - path_keys[k - 1].x) / span);
		}
	}
	return path_keys[path_count - 1].yz;
}

float opacity_at(float ms) {
	if (ms <= opacity_keys[0].x) {
		return opacity_keys[0].y;
	}
	for (int k = 1; k < MAX_KEYS; k++) {
		if (k >= opacity_count) {
			break;
		}
		if (ms <= opacity_keys[k].x) {
			float span = opacity_keys[k].x - opacity_keys[k - 1].x;
			return span <= 0.0 ? opacity_keys[k].y : mix(opacity_keys[k - 1].y, opacity_keys[k].y, (ms - opacity_keys[k - 1].x) / span);
		}
	}
	return opacity_keys[opacity_count - 1].y;
}

void vertex() {
	float ms = (now_ms - INSTANCE_CUSTOM.x) * INSTANCE_CUSTOM.y;
	bool shows = INSTANCE_CUSTOM.z < 0.5 && ms >= 0.0 && (effect_loops || ms < life_ms);
	if (effect_loops) {
		ms = mod(ms, life_ms);
	}
	shows = shows && ms >= from_ms && ms < to_ms;
	float played = ms - from_ms + (track_loops ? loop_offset_ms : 0.0);
	int index = int(floor(played * fps / 1000.0 + 0.000001));
	if (track_loops) {
		index = index - frames * int(floor(float(index) / float(frames)));
	} else if (hold_last) {
		index = clamp(index, 0, frames - 1);
	} else {
		shows = shows && index < frames;
	}
	fade = opacity * (opacity_count > 0 ? opacity_at(ms) : 1.0);
	shows = shows && fade > 0.002;
	vec2 corner = UV;   // the mesh is one quad: (0,0) top-left to (1,1)
	vec2 at = path_count > 0 ? path_at(ms) : centre;
	VERTEX = shows ? origin + at * centre_scale + corner * size : vec2(0.0);
	vec2 in_cell = vec2(corner.x, flip_v ? 1.0 - corner.y : corner.y);
	UV = (vec2(float(index % columns), float(index / columns)) + in_cell) * cell_uv;
	tint = COLOR;   // the copy's tint times the batch node's modulate
}
