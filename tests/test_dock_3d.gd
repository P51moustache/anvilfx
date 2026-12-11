extends SceneTree
## Headless checks for the dock in 3D scenes: godot --headless -s tests/test_dock_3d.gd (exits 1 on a failure).
## Adding under a 3D node gives an AnvilFXEffect3D, a 3D drop lands on the ground, the preview stage shows the effect
## in 3D, Copy code writes spawn3d().

const Placer = preload("res://addons/anvilfx/dock/placer.gd")
const Stage = preload("res://addons/anvilfx/dock/stage.gd")
const StageWorld3D = preload("res://addons/anvilfx/dock/stage_world_3d.gd")
const SpawnCode = preload("res://addons/anvilfx/dock/spawn_code.gd")
const EffectDrag = preload("res://addons/anvilfx/dock/effect_drag.gd")
const PiecesPanel = preload("res://addons/anvilfx/dock/pieces_panel.gd")
const ActionBar = preload("res://addons/anvilfx/dock/action_bar.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	_placing()
	_dropping()
	await _staging()
	_framing()
	_code()
	_no_split_in_3d()
	print("dock 3D tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _placing() -> void:
	var scene_path := AnvilFX.scene_path("pulse-laser", "hit")
	var unit := Node3D.new()
	unit.position = Vector3(2, 0, 0)
	root.add_child(unit)
	var node := Placer.instance(scene_path, unit, Vector3(3, 1, 0), 1.5, {"holdout": 0.4, "pieces": {"hit": {"scale": 2.0}}})
	_check(node is AnvilFXEffect3D, "a 3D parent gets an AnvilFXEffect3D")
	_check(node.effect != null and node.effect.resource_path.ends_with("pulse-laser/effect.json"), "it plays the pack's effect.json")
	_check(node.sheet == "hit", "the chosen sheet carries over")
	_check(node.position == Vector3(1, 1, 0), "a 3D drop point lands in the parent's space")
	_check(node.speed_scale == 1.5 and node.holdout_opacity == 0.4, "dock speed and customizations apply")
	_check(node.get_piece_property("hit", "scale") == 2.0, "piece customizations apply")
	_check(node.get_child_count() == 0, "no children to own: it saves as one node")
	unit.add_child(node)
	var again := Placer.instance(scene_path, unit)
	_check(again.name != node.name and again.position == Vector3.ZERO, "a second one gets a free name, on the origin")
	_check(again.get_piece_property("hit", "scale") != 2.0, "one node's customizations don't reach the next")
	again.free()
	unit.free()

	var flat := Node2D.new()
	root.add_child(flat)
	var node_2d := Placer.instance(scene_path, flat, Vector2(10, 20))
	_check(node_2d is AnvilFXEffect and node_2d.position == Vector2(10, 20), "a 2D parent still gets the 2D effect")
	node_2d.free()
	flat.free()


func _staging() -> void:
	var json := "res://effects/anvilfx-starter/shell-impact/effect.json"
	var stage := Stage.new()
	stage.size = Vector2(400, 300)
	root.add_child(stage)
	_check(stage.show_effect(json) is AnvilFXEffect, "the stage starts in 2D")
	stage.three_d = true
	var effect = stage.show_effect(json, "", false)
	await process_frame
	_check(effect is AnvilFXEffect3D, "a 3D stage shows an AnvilFXEffect3D")
	_check(effect.get_viewport().get_camera_3d() != null, "its viewport has a camera looking at it")
	_check(effect.frame_count() > 0 and effect.effect.resource_path == json, "it plays the chosen effect")
	effect.play()
	effect.seek_frame(2)
	_check(effect.current_frame() == 2, "the player controls can seek it")
	_check("impact" in effect.event_names() and not effect.event_frames().is_empty(),
			"its events reach the scrubber marks and the copied code (%s)" % [effect.event_names()])
	stage.three_d = false
	_check(stage.show_effect(json) is AnvilFXEffect, "back to 2D on the next effect")
	stage.free()


func _framing() -> void:
	var room := Vector2(400, 300)
	var half_view := tan(deg_to_rad(StageWorld3D.FOV) / 2.0)
	var d := StageWorld3D.distance_for(Vector2(2, 1), room, 0.0, 0.02)
	var tall := 1.0 / (2.0 * d * half_view)   # share of the view's height the effect takes at that distance
	var wide := 2.0 / (2.0 * d * half_view * room.x / room.y)
	_check(is_equal_approx(maxf(tall / StageWorld3D.FIT_SHARE.y, wide / StageWorld3D.FIT_SHARE.x), 1.0),
			"fit fills the stage as the 2D stage does (%.2f tall, %.2f wide)" % [tall, wide])
	var at_2x := StageWorld3D.distance_for(Vector2(2, 1), room, 2.0, 0.02)
	var px_per_px := 0.02 * room.y / (2.0 * at_2x * half_view)
	_check(is_equal_approx(px_per_px, 2.0), "zoom 2× draws each in-game px 2 screen px across (%.2f)" % px_per_px)
	_check(StageWorld3D.distance_for(Vector2(0.001, 0.001), room, 0.0, 0.02) == StageWorld3D.DISTANCE_RANGE.x,
			"a tiny effect never puts the camera inside it")


func _dropping() -> void:
	var hit := EffectDrag.to_ground(Vector3(0, 10, 10), Vector3(0, -1, -1))
	_check(hit.is_equal_approx(Vector3(0, 0, 0)), "a drop looking down lands where the ray meets the ground (%s)" % hit)
	var ahead := EffectDrag.to_ground(Vector3(0, 2, 0), Vector3(0, 0, -1))
	_check(ahead.is_equal_approx(Vector3(0, 2, -EffectDrag.DROP_AHEAD)), "a level drop lands a little ahead (%s)" % ahead)
	var up := EffectDrag.to_ground(Vector3(0, 2, 0), Vector3(0, 1, 0))
	_check(up.is_equal_approx(Vector3(0, 2 + EffectDrag.DROP_AHEAD, 0)), "a drop looking up lands ahead, not behind")


func _code() -> void:
	var entry := {"id": "shell-impact", "title": "Shell Impact", "sheet_scenes": {}, "sheets": ["puff", "scuff"],
			"loops": false}
	var code_3d := SpawnCode.spawn_code(entry, "", 1.0, {"split_pieces": true, "holdout": 0.5}, true)
	_check("AnvilFX.spawn3d(\"shell-impact\", global_position, {\"holdout\": 0.5})" in code_3d,
			"3D copy writes spawn3d without the 2D-only split_pieces:\n" + code_3d)
	_check("billboard" in code_3d, "3D copy mentions the billboard option")
	var hinted_3d := SpawnCode.spawn_code(entry, "", 1.0, {}, true, PackedStringArray(["impact"]))
	_check("\"juice_on\": \"impact\"" in hinted_3d and "\"sound\"" in hinted_3d,
			"3D copy offers the impact hooks and a sound:\n" + hinted_3d)
	var code_2d := SpawnCode.spawn_code(entry, "", 1.0, {"split_pieces": true})
	_check("AnvilFX.spawn(\"shell-impact\", global_position, {\"split_pieces\": true})" in code_2d,
			"2D copy unchanged:\n" + code_2d)


## A 3D node takes the effect as one AnvilFXEffect3D: the split tick neither shows nor labels the Add button there.
func _no_split_in_3d() -> void:
	var panel := PiecesPanel.new()
	var bar := ActionBar.new()
	root.add_child(panel)
	root.add_child(bar)
	panel.show_entry({"id": "shell-impact", "sheets": ["puff", "scuff"]})
	for box: CheckBox in panel.find_children("*", "CheckBox", true, false):
		if box.text.begins_with("Split"):
			box.button_pressed = true
	_check(panel.offers_split() and panel.splits(""), "2D: a many-sheet effect offers the split")
	bar.show_state(true, 1.0, panel.splits(""))
	_check(_add_text(bar).ends_with("split"), "2D: Add says it splits (%s)" % _add_text(bar))
	panel.set_three_d(true)
	_check(not panel.offers_split() and not panel.splits(""), "3D: no split offered")
	_check(not panel.customizations("").has("split_pieces"), "3D: placing gets no split_pieces")
	bar.show_state(true, 1.0, panel.splits(""))
	_check(not "split" in _add_text(bar), "3D: Add does not say split (%s)" % _add_text(bar))
	panel.set_three_d(false)
	_check(panel.offers_split() and panel.splits(""), "back in 2D the tick still holds")
	panel.free()
	bar.free()


func _add_text(bar: Node) -> String:
	for button: Button in bar.find_children("*", "Button", true, false):
		if button.text.begins_with("Add"):
			return button.text
	return ""
