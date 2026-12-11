extends SceneTree
## Headless checks for browsing the dock from the keyboard: godot --headless -s tests/test_dock_keys.gd (exits 1 on a
## failure). Arrows move across the shown cards and choose them, Enter adds, Space replays, Up from the top row and
## Ctrl+F go to the search field, Down there comes back, and the focused card wears the theme's focus ring.

const Dock = preload("res://addons/anvilfx/dock/dock.gd")
const Grid = preload("res://addons/anvilfx/dock/effect_grid.gd")
const Look = preload("res://addons/anvilfx/dock/look.gd")
const DockTheme = preload("res://addons/anvilfx/dock/dock_theme.gd")
const DOCK_SIZE = Vector2(1100, 600)

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_check_steps()
	_check_ring()
	await _check_dock()
	if not _failures:
		print("dock key tests: all passed")
	quit(1 if _failures else 0)


func _check_steps() -> void:
	# 7 cards, 3 wide:  0 1 2 / 3 4 5 / 6
	_check(Grid.step(1, 7, 3, Vector2i.RIGHT) == 2, "Right moves one card on")
	_check(Grid.step(2, 7, 3, Vector2i.RIGHT) == 3, "Right at a row's end runs on to the next row")
	_check(Grid.step(6, 7, 3, Vector2i.RIGHT) == 6, "Right on the last card stays")
	_check(Grid.step(0, 7, 3, Vector2i.LEFT) == 0, "Left on the first card stays")
	_check(Grid.step(1, 7, 3, Vector2i.DOWN) == 4, "Down moves one row")
	_check(Grid.step(5, 7, 3, Vector2i.DOWN) == 6, "Down above a shorter last row lands on its last card")
	_check(Grid.step(6, 7, 3, Vector2i.DOWN) == 6, "Down on the last row stays")
	_check(Grid.step(4, 7, 3, Vector2i.UP) == 1, "Up moves one row")
	_check(Grid.step(2, 7, 3, Vector2i.UP) == -1, "Up from the top row leaves the grid")


func _check_ring() -> void:
	var theme := DockTheme.build(2.0)
	var ring := theme.get_stylebox("focus", Look.CARD) as StyleBoxFlat
	_check(ring != null and not ring.draw_center and ring.shadow_color.a > 0.0, "the theme has a card focus glow")
	_check(ring != null and ring.shadow_size == int(2.0 * DockTheme.focus_ring_reach()), "the glow spreads past the card, at scale")


func _key(keycode: Key, command := false) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	event.command_or_control_autoremap = command
	root.push_input(event)


func _focused_entry() -> Dictionary:
	var focus := root.gui_get_focus_owner()
	return focus.entry if focus != null and "entry" in focus else {}


func _check_dock() -> void:
	var dock := Dock.new()
	dock.size = DOCK_SIZE
	var added := []
	dock.add_effect = func(scene: String) -> void: added.append(scene)
	root.add_child(dock)
	dock.reload()
	await process_frame
	await process_frame
	var grid: Grid = dock.find_children("*", "ScrollContainer", true, false).filter(func(n): return n is Grid)[0]
	var entries: Array = dock._entries
	_check(entries.size() >= 4, "the sample effects are listed (%d)" % entries.size())
	if entries.size() < 4:
		return
	var columns: int = grid._flow.columns
	_check(columns >= 2, "the grid lays out at least two columns (%d)" % columns)

	var search: LineEdit = dock._filters._search
	search.grab_focus()
	_key(KEY_DOWN)
	_check(_focused_entry() == entries[0], "Down in the search field focuses the chosen card")
	_check(dock._chosen == entries[0], "the first effect stays chosen")

	_key(KEY_RIGHT)
	_check(_focused_entry() == entries[1], "Right focuses the next card")
	_check(dock._chosen == entries[1], "the focused card is chosen and previewed")
	_key(KEY_DOWN)
	var below: Dictionary = entries[mini(1 + columns, entries.size() - 1)]
	_check(_focused_entry() == below, "Down focuses the card below")

	_key(KEY_ENTER)
	_check(added == [below["scene"]], "Enter adds the focused effect")

	var effect = dock._preview._stage.effect
	effect.seek_frame(effect.frame_count() - 1)
	_key(KEY_SPACE)
	_check(effect.current_frame() == 0 and effect.is_playing(), "Space replays the preview from its first frame")

	_key(KEY_UP)
	_key(KEY_UP)
	_check(root.gui_get_focus_owner() == search, "Up from the top row goes to the search field")

	_key(KEY_DOWN)
	_check(root.gui_get_focus_owner() is Grid.Card, "Down comes back to the cards")
	_key(KEY_F, true)
	_check(root.gui_get_focus_owner() == search, "Ctrl/Cmd+F goes to the search field")

	# Filtered out cards are skipped.
	dock._grid.show_only([entries[0], entries[3]])
	dock._choose(entries[0])
	dock._grid.focus_selected()
	_key(KEY_RIGHT)
	_check(_focused_entry() == entries[3], "arrows skip cards the filter hides")
	dock.queue_free()
