extends Node
## Runs inside an exported game, not the editor: tests/export_smoke.sh exports the project, puts an override.cfg
## beside the binary that adds this script as an autoload (export templates have no --script), and starts the game
## headless. Its main scene, main.tscn, opens as a player's would. Quits with 1 on a failure.
##
## Checks what a shipped game needs: main.tscn opens, AnvilFX finds every starter effect by id (through
## anvilfx_packs.json and through a walk of res:// in the exported pack), and each one spawns with its textures,
## plays and finishes (a looping one keeps playing).

const MAIN = "res://main.tscn"
const STARTERS = ["pulse-laser", "shell-impact", "command-ping", "repair-beam"]
const SHEETS = ["pulse-laser/muzzle", "pulse-laser/flight", "pulse-laser/hit"]
const LOOPING = ["pulse-laser/flight"]   # a bolt in flight loops until the game frees it
const TIMEOUT_MS = 15000   # the longest starter runs 2.1 s; this leaves room for a slow machine

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _run() -> void:
	_check(not OS.has_feature("editor"), "running in an export template, not the editor")
	var tree := get_tree()
	await tree.process_frame
	var main := tree.current_scene
	_check(main != null and main.scene_file_path == MAIN, "main.tscn opens as the main scene")
	_check(main != null and main.get_child_count() > len(STARTERS), "main.tscn built its effects")

	var ids := AnvilFX.ids()
	_check(not AnvilFX._walked, "ids come from anvilfx_packs.json, no walk of res://")
	for id in STARTERS + SHEETS:
		_check(id in ids, "AnvilFX.ids() lists %s" % id)
	# a game exported before the pack list existed walks res:// in the pack instead
	var kept_path: String = AnvilFX._manifest_path
	AnvilFX._manifest_path = "res://no_such_pack_list.json"
	AnvilFX.refresh()
	var walked_ids := AnvilFX.ids()
	_check(AnvilFX._walked and walked_ids == ids, "a walk of res:// in the exported pack finds the same ids")
	AnvilFX._manifest_path = kept_path
	AnvilFX.refresh()

	var finished := {}   # id -> it emitted finished
	var freed := {}      # id -> it left the tree
	var looping: Array = []
	for id in STARTERS + SHEETS:
		var node := AnvilFX.spawn(id, Vector2(200, 200))
		_check(node != null, "spawn(\"%s\") returns an effect" % id)
		if node == null:
			continue
		_check(_textured(node), "%s has its textures" % id)
		if id in LOOPING:
			looping.append(node)
			continue
		finished[id] = false
		freed[id] = false
		node.finished.connect(func(): finished[id] = true)
		node.tree_exited.connect(func(): freed[id] = true)

	var start := Time.get_ticks_msec()
	while freed.values().has(false) and Time.get_ticks_msec() - start < TIMEOUT_MS:
		await tree.process_frame
	for id in finished:
		_check(finished[id], "%s finished" % id)
		_check(freed[id], "%s freed itself" % id)
	for node in looping:
		_check(node.is_inside_tree() and node.is_playing(), "%s keeps looping until freed" % node.name)
		AnvilFX.release(node)

	print("export smoke: %s" % ("passed" if _failures == 0 else "%d failed" % _failures))
	tree.quit(1 if _failures else 0)


## Every layer sprite of the effect has a texture (a missed import would leave them blank but still "finish").
func _textured(node: Node) -> bool:
	var sprites := node.find_children("*", "Sprite2D", true, false)
	if sprites.is_empty():
		return false
	for sprite in sprites:
		if (sprite as Sprite2D).texture == null:
			return false
	return true
