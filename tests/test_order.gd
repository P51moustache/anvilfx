extends SceneTree
## Headless checks for ordering a custom effect: godot --headless -s tests/test_order.gd (exits 1 on a failure).
## The rules (custom_order.gd), the dialog's answers and its Continue button, and the top bar's Order button.

const CustomOrder = preload("res://addons/anvilfx/dock/custom_order.gd")
const OrderDialog = preload("res://addons/anvilfx/dock/order_dialog.gd")
const TopBar = preload("res://addons/anvilfx/dock/top_bar.gd")
const WIDE = Vector2(1800, 60)
const BRIEF = "A green poison cloud that puffs up & lingers, then fades"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_check_rules()
	_check_url()
	await _check_dialog()
	await _check_button()
	if not _failures:
		print("order tests: all passed")
	quit(1 if _failures else 0)


func _check_rules() -> void:
	var good := {"brief": BRIEF, "view": "side", "px": 64, "screenshot": ""}
	_check(CustomOrder.problem(good) == "", "a full order can be sent")
	_check(CustomOrder.problem(good.merged({"brief": "  fire  "}, true)) != "", "a few letters are not a brief")
	_check(CustomOrder.problem(good.merged({"view": "first-person"}, true)) != "", "an unknown view is refused")
	_check(CustomOrder.problem(good.merged({"px": 7}, true)) != "", "a size not offered is refused")
	_check(CustomOrder.problem(good.merged({"screenshot": "/tmp/notes.txt"}, true)) != "", "a screenshot must be an image")
	_check(CustomOrder.problem(good.merged({"screenshot": "/tmp/Game.PNG"}, true)) == "", "a PNG screenshot is fine")
	_check(CustomOrder.view_label("isometric") == "Isometric", "views have labels")


func _check_url() -> void:
	var order := {"brief": "  " + BRIEF + "\n", "view": "top-down", "px": 128, "screenshot": ""}
	var url := CustomOrder.form_url(order, "1.8", "4.3.stable")
	_check(url.begins_with(CustomOrder.FORM_URL + "?product=anvilfx&"), "the address is the order form's, for AnvilFX")
	_check(url.ends_with("&utm_source=dock&utm_medium=plugin&utm_campaign=anvilfx&utm_content=custom-order"),
			"the order link is tagged like the dock's other links")
	_check(url.contains("view=top-down") and url.contains("px=128"), "view and size are filled in")
	_check(url.contains("brief=" + BRIEF.uri_encode() + "&"), "the brief is trimmed and encoded (& cannot split it)")
	_check(url.contains("v=1.8") and url.contains("godot=4.3.stable"), "addon and Godot versions go along")
	_check(not url.contains("shot="), "no screenshot flag without a screenshot")
	_check(CustomOrder.form_url(order.merged({"screenshot": "/tmp/a.png"}, true)).contains("shot=1"),
			"a screenshot asks the form for it")
	var long_order := order.merged({"brief": "x".repeat(5000)}, true)
	_check(CustomOrder.brief_text(long_order).length() == CustomOrder.MAX_BRIEF, "a long brief is cut")
	_check(CustomOrder.form_url(long_order, "1.8", "4.3.stable").length() < 2000, "the address stays short enough to open")


func _check_dialog() -> void:
	var dialog := OrderDialog.new()
	root.add_child(dialog)
	await process_frame
	_check(dialog.get_ok_button().disabled, "Continue waits for a description")
	_check(dialog.get_ok_button().text.contains(CustomOrder.PRICE), "Continue shows the price")
	dialog.fill(BRIEF, "isometric", 256)
	_check(not dialog.get_ok_button().disabled, "Continue is on once the effect is described")
	var sent: Array = []
	dialog.order_requested.connect(func(order: Dictionary) -> void: sent.append(order))
	dialog.confirmed.emit()
	_check(sent.size() == 1, "Continue sends one order")
	if sent.size() == 1:
		_check(sent[0] == {"brief": BRIEF, "view": "isometric", "px": 256, "screenshot": ""}, "the order holds the answers")
	var shot := OS.get_user_data_dir().path_join("test_order_shot.png")
	Image.create(8, 8, false, Image.FORMAT_RGBA8).save_png(shot)
	dialog.use_screenshot(shot)
	_check(dialog.order()["screenshot"] == shot, "a screenshot is attached")
	dialog.use_screenshot(shot.get_basename() + ".missing.png")
	_check(dialog.order()["screenshot"] == shot, "an unreadable file keeps the last good screenshot")
	dialog.use_screenshot("")
	_check(dialog.order()["screenshot"] == "", "Remove drops the screenshot")
	DirAccess.remove_absolute(shot)
	dialog.queue_free()


func _check_button() -> void:
	var bar := TopBar.new()
	bar.size = WIDE
	root.add_child(bar)
	await process_frame
	var order_button: Button = null
	for node in bar.find_children("*", "Button", true, false):
		if node.get_meta("words", "") == "Order a custom effect...":
			order_button = node
	_check(order_button != null, "the bar has an Order a custom effect button")
	var heard := [0]
	bar.order_pressed.connect(func() -> void: heard[0] += 1)
	if order_button != null:
		order_button.pressed.emit()
	_check(heard[0] == 1, "the Order button sends order_pressed once")
	bar.queue_free()
