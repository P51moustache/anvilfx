// Turns a light layer toward the game's palette (game_palette.gd): each pixel keeps its OKLab lightness, so the glow
// and the painting stay as made, and takes the hue of the palette colours nearest its own, weighted by how near.
// `recolour` 0 leaves the layer exactly as made. Multiply holdouts never include this: a coloured shadow would
// colour the ground under it. 3D shaders sample linear colour and #define RECOLOUR_LINEAR first.

uniform vec3 palette[8];          // per vivid game colour: its hue as a unit OKLab (a, b) and the saturation it keeps
uniform int palette_size = 0;     // 0 with recolour on: the game is grey, so the effect greys
uniform float recolour = 0.0;     // 0 as made .. 1 fully in the game's colours

const float HUE_SHARPNESS = 6.0;     // how strongly the nearest palette hue wins over the others
const float HUE_EPSILON = 0.00001;   // a chroma or direction shorter than this has no hue

vec3 recolour_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 recolour_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

vec3 recolour_to_oklab(vec3 c) {
	vec3 lms = pow(max(vec3(
			0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b,
			0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b,
			0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b), vec3(0.0)), vec3(1.0 / 3.0));
	return vec3(0.2104542553 * lms.x + 0.7936177850 * lms.y - 0.0040720468 * lms.z,
			1.9779984951 * lms.x - 2.4285922050 * lms.y + 0.4505937099 * lms.z,
			0.0259040371 * lms.x + 0.7827717662 * lms.y - 0.8086757660 * lms.z);
}

vec3 recolour_from_oklab(vec3 lab) {
	vec3 lms = vec3(lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z,
			lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z,
			lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z);
	lms = lms * lms * lms;
	return vec3(4.0767416621 * lms.x - 3.3077115913 * lms.y + 0.2309699292 * lms.z,
			-1.2684380046 * lms.x + 2.6097574011 * lms.y - 0.3413193965 * lms.z,
			-0.0041960863 * lms.x - 0.7034186147 * lms.y + 1.7076147010 * lms.z);
}

vec3 recolour_rgb(vec3 rgb) {
	if (recolour <= 0.0) {
		return rgb;
	}
#ifdef RECOLOUR_LINEAR
	vec3 lab = recolour_to_oklab(rgb);
#else
	vec3 lab = recolour_to_oklab(recolour_linear(rgb));
#endif
	float chroma = length(lab.yz);
	vec2 hue = chroma > HUE_EPSILON ? lab.yz / chroma : vec2(1.0, 0.0);
	vec2 toward = vec2(0.0);
	float keep = 0.0;
	float total = 0.0;
	for (int i = 0; i < palette_size; i++) {
		float weight = exp((dot(hue, palette[i].xy) - 1.0) * HUE_SHARPNESS);
		toward += palette[i].xy * weight;
		keep += palette[i].z * weight;
		total += weight;
	}
	vec2 ab = vec2(0.0);
	if (total > 0.0 && length(toward) > HUE_EPSILON) {
		ab = normalize(toward) * chroma * keep / total;
	}
	vec3 matched = clamp(recolour_from_oklab(vec3(lab.x, ab)), 0.0, 1.0);
#ifndef RECOLOUR_LINEAR
	matched = recolour_srgb(matched);
#endif
	return mix(rgb, matched, recolour);
}
