@tool
extends RefCounted
## The game's palette: the main colours of a screenshot of the game, which every AnvilFXEffect is recoloured toward
## (recolour.gdshaderinc). The AnvilFX dock picks them from a dropped screenshot and keeps them in Project Settings
## (anvilfx/game_palette/*), so an exported game plays its effects in the same colours. An effect's
## `match_game_colours` turns it off for that effect.
##
## The colours are matched in OKLab, a space where equal steps look equal: each painted pixel keeps its lightness
## (the glow and the painting stay as made) and turns toward the palette colour nearest its own hue.

const COLOURS_SETTING = "anvilfx/game_palette/colours"
const STRENGTH_SETTING = "anvilfx/game_palette/strength"
const DEFAULT_STRENGTH = 0.75   # strong enough to read as the game's, with some of the painting's own colour left
const MAIN_COLOURS = 4          # the colours covering most of a screenshot: its ground, sky, walls
const ACCENTS = 2               # then its most vivid small colours (a team colour, a button), which effects often want
const MAX_UNIFORMS = 8          # the size of the shader's palette array (recolour.gdshaderinc)
const SAMPLE_SIDE = 96          # a screenshot is shrunk to this many px on its long side before clustering
const CLUSTERS = 12             # k-means clusters; more than the colours kept, so small accents get their own
const ITERATIONS = 12           # k-means passes; the clusters have settled by then on game screenshots
const MIN_SHARE = 0.015         # a main colour covers at least this share of the screenshot
const ACCENT_SHARE = 0.003      # an accent covers at least this: less is a stray pixel, not a game colour
const SAME_COLOUR = 0.05        # OKLab distance under which two clusters read as one colour
const VIVID_CHROMA = 0.04       # OKLab chroma below this is a grey: it has no hue for an effect to turn toward
const FULL_CHROMA = 0.12        # a palette colour this vivid keeps an effect's full saturation
const MIN_CHROMA_KEEP = 0.8     # a muted palette still leaves an effect this share of its saturation: effects are light
const IMAGE_EXTENSIONS = ["png", "jpg", "jpeg", "webp", "bmp", "tga"]

static var _cached_key := []
static var _cached_look := []


## The saved palette (empty: effects play as made).
static func colours() -> PackedColorArray:
	var saved = ProjectSettings.get_setting(COLOURS_SETTING, PackedColorArray())
	return PackedColorArray(saved) if saved is PackedColorArray or saved is Array else PackedColorArray()


## How strongly effects take the palette: 0 as made, 1 fully in the game's colours.
static func strength() -> float:
	return clampf(float(ProjectSettings.get_setting(STRENGTH_SETTING, DEFAULT_STRENGTH)), 0.0, 1.0)


## Set the palette for every effect now. It lasts once Project Settings are saved (the dock has the plugin save them).
## No colours clears it.
static func store(palette: PackedColorArray, how_strong: float) -> void:
	if palette.is_empty():
		ProjectSettings.set_setting(COLOURS_SETTING, null)
		ProjectSettings.set_setting(STRENGTH_SETTING, null)
		return
	ProjectSettings.set_setting(COLOURS_SETTING, palette)
	ProjectSettings.set_setting(STRENGTH_SETTING, clampf(how_strong, 0.0, 1.0))


## [uniforms, strength] for an effect's shaders: the saved palette when `on`, else nothing (as made).
static func look(on: bool) -> Array:
	var saved := colours()
	if not on or saved.is_empty():
		return [PackedVector3Array(), 0.0]
	var key := [saved, strength()]
	if key != _cached_key:
		_cached_key = key
		_cached_look = [uniforms(saved), key[1]]
	return _cached_look


## The palette as the shader reads it: per vivid colour, its hue as a unit (a, b) direction and how much of an
## effect's saturation it keeps. Greys have no hue and are left out; a grey game leaves none, so effects grey.
static func uniforms(palette: PackedColorArray) -> PackedVector3Array:
	var out := PackedVector3Array()
	for colour in palette:
		var lab := to_oklab(colour)
		var chroma := _chroma(lab)
		if chroma < VIVID_CHROMA or out.size() >= MAX_UNIFORMS:
			continue
		var hue := Vector2(lab.y, lab.z) / chroma
		out.append(Vector3(hue.x, hue.y, clampf(chroma / FULL_CHROMA, MIN_CHROMA_KEEP, 1.0)))
	return out


## The main colours of `image`, most of the picture first, then up to `accents` vivid small ones, most vivid first.
static func extract(image: Image, count: int = MAIN_COLOURS, accents: int = ACCENTS) -> PackedColorArray:
	var points := _sample(image)
	if points.is_empty():
		return PackedColorArray()
	var centres := _first_centres(points, mini(CLUSTERS, points.size()))
	var shares := PackedFloat32Array()
	for i in ITERATIONS:
		shares = _settle(points, centres)
	var order := range(centres.size())
	order.sort_custom(func(a: int, b: int) -> bool: return shares[a] > shares[b])
	var kept: Array[Vector3] = []
	for i in order:
		if shares[i] >= MIN_SHARE and kept.size() < count and _is_new(centres[i], kept):
			kept.append(centres[i])
	order.sort_custom(func(a: int, b: int) -> bool: return _chroma(centres[a]) > _chroma(centres[b]))
	var main := kept.size()
	for i in order:
		if kept.size() < main + accents and shares[i] >= ACCENT_SHARE and _chroma(centres[i]) >= VIVID_CHROMA \
				and _is_new(centres[i], kept):
			kept.append(centres[i])
	var out := PackedColorArray()
	for lab in kept:
		out.append(from_oklab(lab))
	return out


## The main colours of the image file at `path` (an OS path or res://); empty if it is not a readable image.
static func extract_file(path: String, count: int = MAIN_COLOURS) -> PackedColorArray:
	var image := Image.load_from_file(path) if is_image(path) and FileAccess.file_exists(path) else null
	return extract(image, count) if image != null and not image.is_empty() else PackedColorArray()


static func is_image(path: String) -> bool:
	return path.get_extension().to_lower() in IMAGE_EXTENSIONS


## A colour (sRGB, as the editor shows it) in OKLab: x lightness, y green-red, z blue-yellow.
static func to_oklab(colour: Color) -> Vector3:
	var c := colour.srgb_to_linear()
	var l := _cbrt(0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b)
	var m := _cbrt(0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b)
	var s := _cbrt(0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b)
	return Vector3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
			1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
			0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


static func from_oklab(lab: Vector3) -> Color:
	var l := pow(lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z, 3.0)
	var m := pow(lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z, 3.0)
	var s := pow(lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z, 3.0)
	var linear := Color(clampf(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s, 0.0, 1.0),
			clampf(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s, 0.0, 1.0),
			clampf(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s, 0.0, 1.0))
	return linear.linear_to_srgb()


static func _chroma(lab: Vector3) -> float:
	return Vector2(lab.y, lab.z).length()


static func _is_new(lab: Vector3, kept: Array[Vector3]) -> bool:
	return kept.all(func(other: Vector3) -> bool: return other.distance_to(lab) >= SAME_COLOUR)


static func _cbrt(value: float) -> float:
	return pow(maxf(value, 0.0), 1.0 / 3.0)


## The screenshot shrunk and read as OKLab points (see-through pixels skipped).
static func _sample(image: Image) -> Array[Vector3]:
	var small := image.duplicate() as Image
	if small.is_compressed():
		small.decompress()
	small.convert(Image.FORMAT_RGBA8)
	var long_side := maxi(small.get_width(), small.get_height())
	if long_side > SAMPLE_SIDE:
		var k := float(SAMPLE_SIDE) / long_side
		small.resize(maxi(1, roundi(small.get_width() * k)), maxi(1, roundi(small.get_height() * k)),
				Image.INTERPOLATE_NEAREST)   # real pixels: a filter would invent blends at every edge
	var points: Array[Vector3] = []
	for y in small.get_height():
		for x in small.get_width():
			var pixel := small.get_pixel(x, y)
			if pixel.a >= 0.5:
				points.append(to_oklab(pixel))
	return points


## Starting centres, the same every run: the point nearest the average, then each time the point farthest from
## every centre so far, so a small vivid accent gets a centre of its own.
static func _first_centres(points: Array[Vector3], count: int) -> Array[Vector3]:
	var mean := Vector3.ZERO
	for point in points:
		mean += point
	mean /= points.size()
	var nearest := 0
	for i in points.size():
		if points[i].distance_squared_to(mean) < points[nearest].distance_squared_to(mean):
			nearest = i
	var centres: Array[Vector3] = [points[nearest]]
	var gaps := PackedFloat32Array()
	gaps.resize(points.size())
	for i in points.size():
		gaps[i] = points[i].distance_squared_to(centres[0])
	while centres.size() < count:
		var far := 0
		for i in points.size():
			if gaps[i] > gaps[far]:
				far = i
		if gaps[far] <= 0.0:
			break   # fewer distinct colours than clusters
		centres.append(points[far])
		for i in points.size():
			gaps[i] = minf(gaps[i], points[i].distance_squared_to(points[far]))
	return centres


## One k-means pass: each point joins its nearest centre, each centre moves to its points' average. Returns the
## share of the points each centre holds.
static func _settle(points: Array[Vector3], centres: Array[Vector3]) -> PackedFloat32Array:
	var sums: Array[Vector3] = []
	var counts := PackedInt32Array()
	sums.resize(centres.size())
	sums.fill(Vector3.ZERO)
	counts.resize(centres.size())
	for point in points:
		var best := 0
		var best_gap := INF
		for i in centres.size():
			var gap := point.distance_squared_to(centres[i])
			if gap < best_gap:
				best_gap = gap
				best = i
		sums[best] += point
		counts[best] += 1
	var shares := PackedFloat32Array()
	shares.resize(centres.size())
	for i in centres.size():
		if counts[i] > 0:
			centres[i] = sums[i] / counts[i]
		shares[i] = float(counts[i]) / points.size()
	return shares
