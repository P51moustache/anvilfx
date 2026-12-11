@tool
extends EditorDebuggerPlugin
## Live tuning's wire in the editor: hands the running game's reports (live/live_tune.gd's PLAYED) to the dock's
## LiveSites, and carries the tuning back to the game. A run starting or stopping starts or stops the sites' run.

const LiveTune = preload("../live/live_tune.gd")

var _sites = null   # live_sites.gd


func _init(sites) -> void:
	_sites = sites
	_sites.send = send


## Send `message` with `data` to every running game this editor debugs.
func send(message: String, data: Array) -> void:
	for session in get_sessions():
		if session.is_active():
			session.send_message(message, data)


func _setup_session(session_id: int) -> void:
	var session := get_session(session_id)
	session.started.connect(_sites.start_run)
	session.stopped.connect(_sites.stop_run)


func _has_capture(capture: String) -> bool:
	return capture == LiveTune.CAPTURE


func _capture(message: String, data: Array, _session_id: int) -> bool:
	return _sites.capture(message, data)
