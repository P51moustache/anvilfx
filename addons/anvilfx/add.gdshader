// One layer of an AnvilFX sheet. Fades by `opacity` and hides everything left of `cut_u` (atlas UV),
// feathered over `feather_u`, so a trail strip can be revealed from its head. The node's `modulate` tints and
// fades it too (a multiply holdout only fades: tinting a shadow would colour the ground).
shader_type canvas_item;
render_mode blend_add;

uniform float opacity = 1.0;
uniform float cut_u = -1.0;
uniform float feather_u = 0.0001;
// A hard cut that keeps only atlas UV.x in [physical_min_u, physical_max_u): the part of a moving cell past a
// wall or edge the effect was made against (a track's "clipX" keys, set_clip_x()).
uniform bool physical_clip_enabled = false;
uniform float physical_min_u = 0.0;
uniform float physical_max_u = 1.0;

#include "res://addons/anvilfx/recolour.gdshaderinc"

varying vec4 tint;

void vertex() {
	tint = COLOR;   // modulate times self_modulate
}

void fragment() {
	if (physical_clip_enabled && (UV.x < physical_min_u || UV.x >= physical_max_u)) {
		discard;
	}
	vec4 c = texture(TEXTURE, UV);
	float k = clamp((UV.x - cut_u) / feather_u, 0.0, 1.0) * opacity * tint.a;
	COLOR = vec4(recolour_rgb(c.rgb) * tint.rgb * k, c.a);
}
