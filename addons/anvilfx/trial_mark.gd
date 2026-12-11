@tool
extends Node2D
## The small "AnvilFX trial" mark along the bottom of a trial effect: one from a paid pack's low-resolution copy that ships with the
## addon (addons/anvilfx/trials/), whose effect.json carries a "trial" entry. The effect wears it wherever it plays
## (the dock, the 2D view, the running game), so a tried effect is plain to see as one until the pack is bought.
## AnvilFXEffect adds it as an internal child, so it never saves into a scene; AnvilFXEffect3D shows the same words
## on a Label3D (label_3d()).

const TEXT = "AnvilFX trial"
const FONT_SIZE = 14        # effect px: small beside a 200-400 px effect, still readable at game zoom
const COLOR = Color(1, 1, 1, 0.72)
const OUTLINE = Color(0, 0, 0, 0.6)
const OUTLINE_SIZE = 4      # keeps the words readable on a light floor or over the effect's own glow
const GAP = 6               # between the words and the bottom edge of the effect's drawn area


## Whether an effect's data (its effect.json) is a trial copy.
static func is_trial(data: Dictionary) -> bool:
	return data.get("trial") is Dictionary


## Put the words centred just inside the bottom of `bounds`, the effect's drawn area in its own px: inside it, so
## whatever frames the effect (the dock's Fit preview, a camera) frames the mark too.
func place(bounds: Rect2) -> void:
	position = Vector2(bounds.get_center().x, bounds.end.y - GAP - ThemeDB.fallback_font.get_height(FONT_SIZE))
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var at := Vector2(-width / 2.0, font.get_ascent(FONT_SIZE))
	draw_string_outline(font, at, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE_SIZE, OUTLINE)
	draw_string(font, at, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, COLOR)


## The same mark for a 3D effect: camera-facing words `pixel_size` m per px, as big beside the effect as in 2D.
static func label_3d(pixel_size: float) -> Label3D:
	var label := Label3D.new()
	label.text = TEXT
	label.font_size = FONT_SIZE
	label.outline_size = OUTLINE_SIZE
	label.modulate = COLOR
	label.outline_modulate = OUTLINE
	label.pixel_size = pixel_size
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return label
