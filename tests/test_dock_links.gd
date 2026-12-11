extends SceneTree
## Headless checks for the dock's feedback routes: godot --headless -s tests/test_dock_links.gd (exits 1 on a failure).
## Send feedback goes to the private zlce.io form; the smaller link goes to the public community board. Every link the
## dock and the READMEs open is tagged with where it came from, and with nothing else.

const Dock = preload("res://addons/anvilfx/dock/dock.gd")
const TopBar = preload("res://addons/anvilfx/dock/top_bar.gd")
const Trials = preload("res://addons/anvilfx/dock/trials.gd")
const WIDE = Vector2(1600, 60)
const NARROW = Vector2(200, 60)

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


## Every itch.io or zlce.io link in a README carries utm_source=<source>, so its visits show apart from the dock's.
func _check_readme_links(path: String, source: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var links := RegEx.create_from_string("\\]\\((https://[^)]*(?:itch\\.io|zlce\\.io)[^)]*)\\)").search_all(text)
	_check(not links.is_empty(), path + " links to the shop")
	for found in links:
		var url := found.get_string(1)
		_check(url.contains("utm_source=" + source + "&utm_medium=plugin&utm_campaign=anvilfx"), path + " tags " + url)


func _run() -> void:
	var tag := "?utm_source=dock&utm_medium=plugin&utm_campaign=anvilfx&utm_content="
	_check(Dock.SHOP_URL == "https://thepixelgoblin.itch.io/" + tag + "shop", "Get more packs opens the shop, tagged")
	_check(Dock.FEEDBACK_URL == "https://zlce.io/feedback" + tag + "feedback", "Send feedback opens zlce.io/feedback, tagged")
	_check(Dock.BOARD_URL == "https://thepixelgoblin.itch.io/anvilfx/community" + tag + "requests",
			"board link opens the community board, tagged")
	var trial := {"trial": {"store": "https://thepixelgoblin.itch.io/sword-combat-vfx"}}
	_check(Trials.store_url(trial, "buy") == "https://thepixelgoblin.itch.io/sword-combat-vfx" + tag + "trial-buy",
			"a trial's Buy pack opens its store page, tagged like the dock's other links")
	_check_readme_links("res://README.md", "github")
	_check_readme_links("res://addons/anvilfx/README.md", "readme")

	var bar := TopBar.new()
	bar.size = WIDE
	root.add_child(bar)
	await process_frame
	var feedback: Button = null
	var link: LinkButton = null
	for node in bar.find_children("*", "BaseButton", true, false):
		if node is LinkButton:
			link = node
		elif node.get_meta("words", "") == "Send feedback":
			feedback = node
	_check(feedback != null, "the bar has a Send feedback button")
	_check(link != null and link.text == "Request an effect (public board)", "the bar has the public board link")
	var heard := {"feedback": 0, "board": 0}
	bar.feedback_pressed.connect(func(): heard["feedback"] += 1)
	bar.board_pressed.connect(func(): heard["board"] += 1)
	if feedback != null and link != null:
		feedback.pressed.emit()
		link.pressed.emit()
	_check(heard == {"feedback": 1, "board": 1}, "each control sends its own signal, once")

	bar.size = NARROW
	await process_frame
	await process_frame
	_check(link != null and not link.visible, "the link hides when the bar is too narrow for words")
	_check(feedback != null and feedback.text == "", "buttons fall back to icons when narrow")
	if not _failures:
		print("dock link tests: all passed")
	quit(1 if _failures else 0)
