@tool
extends Control
## Ticks over the transport's scrubber on the frames where the previewed effect fires an event (an "impact"), so
## the moment a hit lands can be found and stepped to. Laid over the slider, it lines each tick up with where the
## grabber stands on that frame. The names go in the slider's tooltip.

const Look = preload("look.gd")
const MARK_WIDTH = 2.0    # design px
const MARK_HEIGHT = 10.0  # design px, centred on the track: taller than the track, shorter than the grabber

var _slider: HSlider
var _frames: Array[int] = []
var _count: int = 1


func _init(slider: HSlider) -> void:
	_slider = slider
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Mark these events ([{"name", "frame"}], as AnvilFXEffect.event_frames() gives them) on a pass of `count` frames.
## Returns the tooltip line naming them ("" when there are none).
func show_events(events: Array, count: int) -> String:
	var frames: Array[int] = []
	var words := PackedStringArray()
	for entry in events:
		frames.append(int(entry["frame"]))
		words.append("%s on frame %d" % [entry["name"], int(entry["frame"]) + 1])
	if frames != _frames or count != _count:
		_frames = frames
		_count = maxi(count, 1)
		queue_redraw()
	return "" if words.is_empty() else "Events: " + ", ".join(words)


## Where the grabber's centre stands on `frame`, in this control's px.
func x_of(frame: int) -> float:
	var grabber := _slider.get_theme_icon("grabber")
	var grab := float(grabber.get_width()) if grabber else 0.0
	var ratio := float(frame) / float(maxi(_count - 1, 1))
	return grab / 2.0 + ratio * maxf(size.x - grab, 0.0)


func _draw() -> void:
	var width := Look.px(self, MARK_WIDTH)
	var height := Look.px(self, MARK_HEIGHT)
	for frame in _frames:
		var x := roundf(x_of(frame) - width / 2.0)
		draw_rect(Rect2(x, (size.y - height) / 2.0, width, height), Look.EVENT)
