extends SceneTree
## Live tuning end to end over Godot's real debugger: godot --headless -s tests/test_live_link.gd (exits 1 on a
## failure). This test stands in for the editor: it listens as the debugger, runs tests/live_game.gd as a game with
## --remote-debug, reads its AnvilFX reports, tunes its sites as the dock would, and checks the game's next shots
## and its looping effect change, then go back when the tuning is reset.

const LiveTune = preload("res://addons/anvilfx/live/live_tune.gd")
const FIRST_PORT = 6301
const PORTS_TRIED = 40
const CONNECT_MS = 15000
const RUN_MS = 30000
const GAME = "res://tests/live_game.gd"
const TINT = Color(1.0, 0.5, 0.2, 0.8)   # a tint sent over the wire: a Color crosses the debugger as one

var _failures := 0
var _server := TCPServer.new()
var _peer: StreamPeerTCP = null
var _inbox := PackedByteArray()   # bytes from the game not yet made into whole messages
var _thread_id := -1     # the game's main thread, as its messages name it (Godot 4.2+ sends one)
var _game_pid := -1
var _reports := {}       # site key -> latest report
var _shot_key := ""
var _loop_key := ""
var _stage := "untuned"  # untuned -> tuned (a shot played tuned) -> reset (a shot played as coded) -> done
var _loop_tuned := false
var _loop_seen := []     # the looping effect's speeds as the game reported them, for a failure message


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _run() -> void:
	var port := _listen()
	_check(port > 0, "a debugger port is free")
	if port > 0:
		_game_pid = OS.create_process(OS.get_executable_path(), ["--headless", "--path",
				ProjectSettings.globalize_path("res://"), "--remote-debug", "tcp://127.0.0.1:%d" % port, "-s", GAME])
		_check(_game_pid > 0, "the game starts")
		if _game_pid > 0:
			await _talk()
			OS.kill(_game_pid)
	print("live link tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _listen() -> int:
	for port in range(FIRST_PORT, FIRST_PORT + PORTS_TRIED):
		if _server.listen(port, "127.0.0.1") == OK:
			return port
	return -1


func _talk() -> void:
	var start := Time.get_ticks_msec()
	while _peer == null and Time.get_ticks_msec() - start < CONNECT_MS:
		if _server.is_connection_available():
			_peer = _server.take_connection()
		await process_frame
	_check(_peer != null, "the game connects to the debugger")
	if _peer == null:
		return
	# Done once the tuning and reset played and a later report counted the shots (reports come every
	# LiveTune.REPORT_EVERY_MS, so a fast game can finish the stages before the second one).
	while not (_stage == "done" and _shot_count() > 1) and Time.get_ticks_msec() - start < RUN_MS:
		_peer.poll()
		for message in _read_messages():
			_on_message(message)
		await process_frame
	if _stage != "done":
		_loop_seen.append("connection status %d" % _peer.get_status())
	_check(_stage == "done", "the game took the tuning and the reset (stopped at \"%s\"; seen: %s; loop site %s)" % [_stage, _loop_seen, _reports.get(_loop_key, {})])
	_check_reports()


## The whole messages that have arrived, read without blocking: get_var() blocks on a message only partly
## arrived, and its socket wait then fails now and then, dropping the connection.
func _read_messages() -> Array:
	var messages := []
	var available := _peer.get_available_bytes() if _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED else 0
	if available > 0:
		var got: Array = _peer.get_partial_data(available)
		if got[0] == OK:
			_inbox.append_array(got[1])
	while _inbox.size() >= 4:
		var size := _inbox.decode_u32(0)
		if _inbox.size() < 4 + size:
			break
		messages.append(bytes_to_var(_inbox.slice(4, 4 + size)))
		_inbox = _inbox.slice(4 + size)
	return messages


func _on_message(message: Variant) -> void:
	if not message is Array or message.size() < 2:
		return
	var name := String(message[0])
	var data: Array = message[-1]
	if message.size() == 3 and name.begins_with("anvilfx"):
		_thread_id = int(message[1])
	if name == LiveTune.PLAYED:
		_on_report(data[0])
	elif name == "anvilfx_test:shot":
		_on_shot(float(data[0]), float(data[1]), data[2])
	elif name == "anvilfx_test:loop":
		_loop_seen.append("%s:%.2f" % [_stage, float(data[0])])
	if name == "anvilfx_test:loop" and _stage != "untuned" and is_equal_approx(float(data[0]), 0.5):
		_loop_tuned = true   # the looping effect, already playing, took its site's new speed


func _on_report(report: Dictionary) -> void:
	_reports[report["key"]] = report
	if report["function"] == "_shoot":
		_shot_key = report["key"]
	elif report["function"] == "_start_loop":
		_loop_key = report["key"]
	if _stage == "untuned" and _shot_key != "" and _loop_key != "":
		_send(LiveTune.TUNE, [_shot_key, {"speed": 2.0, "scale": 1.5, "modulate": TINT}])
		_send(LiveTune.TUNE, [_loop_key, {"speed": 0.5}])
		_stage = "tuned"


func _on_shot(speed: float, scale: float, tint: Color) -> void:
	if _stage == "tuned" and is_equal_approx(speed, 2.0) and is_equal_approx(scale, 1.5) and tint.is_equal_approx(TINT):
		_send(LiveTune.TUNE, [_shot_key, {}])   # Reset in the dock
		_stage = "reset"
	elif _stage == "reset" and is_equal_approx(speed, 1.0) and is_equal_approx(scale, 1.0) and tint == Color.WHITE and _loop_tuned:
		_stage = "done"


func _shot_count() -> int:
	return int(_reports.get(_shot_key, {}).get("count", 0))


func _send(message: String, data: Array) -> void:
	# One write, as the editor sends: put_var() writes the length and the payload apart, and the game's debugger
	# (Godot 4.7) drops the connection when a payload arrives after its length.
	var payload := var_to_bytes([message, _thread_id, data] if _thread_id >= 0 else [message, data])
	var packet := PackedByteArray()
	packet.resize(4)
	packet.encode_u32(0, payload.size())
	packet.append_array(payload)
	_peer.put_data(packet)


func _check_reports() -> void:
	var shot: Dictionary = _reports.get(_shot_key, {})
	_check(shot.get("what") == "shell-impact", "the shot's site names its effect")
	_check(shot.get("source") == GAME and int(shot.get("line", 0)) > 0, "the shot's site is its line in the game (%s)" % shot)
	_check(shot.get("code", {}).get("speed") == 1.0 and shot.get("code", {}).get("scale") == 1.0,
			"the report carries the code's own speed and scale")
	_check(_shot_count() > 1, "later reports count the shots (%d)" % _shot_count())
	_check(_loop_key != _shot_key and _loop_key != "", "the loop and the shot are separate sites")
