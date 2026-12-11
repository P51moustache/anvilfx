@tool
extends RefCounted
## A made-to-measure effect order, without the dialog: the choices it offers, the check before sending, and the order
## form's address with the developer's answers filled in. The form is private (only the AnvilFX team reads it) and
## takes the payment; the finished effect comes back as a pack zip the dock's Install pack takes. Tested headless.

const FORM_URL = "https://zlce.io/order"   # the private order form, which also takes the payment
const PRODUCT = "anvilfx"
## Tagged like the dock's other links (dock.gd LINK_TAG) so the form counts visits that came from the dock.
const UTM = "utm_source=dock&utm_medium=plugin&utm_campaign=anvilfx&utm_content=custom-order"
const PRICE = "$20"                         # one effect, fixed; the form charges this
const DELIVERY = "within 7 days"            # how long the hand-made first orders take
## The camera the developer's game uses: [label, the form's value]. Sets how the effect is drawn.
const VIEWS = [["Top-down", "top-down"], ["Side view", "side"], ["Isometric", "isometric"]]
const SIZES = [32, 64, 128, 256, 512]       # how wide the effect is drawn in the game, in pixels
const DEFAULT_SIZE = 64
const MIN_BRIEF = 12      # fewer letters cannot say what to make ("a fireball" is 10; "a blue fireball" passes)
const MAX_BRIEF = 1200    # keeps the filled-in address under the ~2,000 characters every browser opens
const SHOT_EXTENSIONS = ["png", "jpg", "jpeg", "webp"]


## Why `order` cannot be sent yet, or "" when it can. `order`: {brief, view, px, screenshot}.
static func problem(order: Dictionary) -> String:
	var brief := str(order.get("brief", "")).strip_edges()
	if brief.length() < MIN_BRIEF:
		return "Describe the effect: what it is, its colours, how it moves."
	if not _views().has(order.get("view", "")):
		return "Choose the view your game uses."
	if not SIZES.has(int(order.get("px", 0))):
		return "Choose how big the effect is in your game."
	var shot := str(order.get("screenshot", ""))
	if shot != "" and not SHOT_EXTENSIONS.has(shot.get_extension().to_lower()):
		return "The screenshot must be a PNG, JPG or WebP image."
	return ""


## The order form's address with `order` filled in. The screenshot does not fit in an address: `shot=1` tells the form
## to ask for it, and the dock shows the file so it can be dropped there.
static func form_url(order: Dictionary, addon_version: String = "", godot_version: String = "") -> String:
	var fields := [
		["product", PRODUCT],
		["view", str(order["view"])],
		["px", str(int(order["px"]))],
		["brief", brief_text(order)],
	]
	if str(order.get("screenshot", "")) != "":
		fields.append(["shot", "1"])
	if addon_version != "":
		fields.append(["v", addon_version])
	if godot_version != "":
		fields.append(["godot", godot_version])
	var query := PackedStringArray()
	for field in fields:
		query.append("%s=%s" % [field[0], str(field[1]).uri_encode()])
	query.append(UTM)
	return FORM_URL + "?" + "&".join(query)


## The brief as sent: trimmed and cut to MAX_BRIEF characters.
static func brief_text(order: Dictionary) -> String:
	return str(order.get("brief", "")).strip_edges().left(MAX_BRIEF)


## The view's label for its form value ("" when unknown).
static func view_label(value: String) -> String:
	for view in VIEWS:
		if view[1] == value:
			return view[0]
	return ""


static func _views() -> Array:
	return VIEWS.map(func(view: Array) -> String: return view[1])
