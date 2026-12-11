extends SceneTree
## Headless checks for spawn sounds: godot --headless -s tests/test_sound.gd (exits 1 on a failure).
## The Master bus is muted first, so nothing is heard even with a real audio driver.

const SoundPool = preload("res://addons/anvilfx/sound_pool.gd")
const Pool = preload("res://addons/anvilfx/effect_pool.gd")
const MIX_RATE = 22050
const TONE_SECONDS = 2.0   # long enough to still be playing when checked

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## A silent 8-bit mono clip made in code, so the test needs no audio file.
func _clip() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.mix_rate = MIX_RATE
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	var data := PackedByteArray()
	data.resize(int(MIX_RATE * TONE_SECONDS))
	wav.data = data
	return wav


func _voice_with(stream: AudioStream) -> Node:
	for voice in AnvilFX.sounds().get_children():
		if voice.stream == stream and voice.playing:
			return voice
	return null


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var stage := Node2D.new()
	root.add_child(stage)
	current_scene = stage
	_check_settings()

	# a bare stream plays at the effect's start, from where it is
	var thud := _clip()
	# a first burst in one frame (before the pool's deferred add) shares one pool, not one pool per spawn
	var burst := _clip()
	var first_pool := AnvilFX.sounds()
	for i in 3:
		AnvilFX.spawn("shell-impact", Vector2.ZERO, {"sound": burst})
	_check(AnvilFX.sounds() == first_pool, "same-frame sounds() calls return one pool")
	AnvilFX.spawn("shell-impact", Vector2(40, 30), {"sound": thud})
	await _frames(2)
	var pools := root.get_children().filter(func(n: Node) -> bool: return n.get_script() == SoundPool)
	_check(pools.size() == 1 and pools[0] == first_pool, "a same-frame burst makes one sound pool")
	var voice := _voice_with(thud)
	_check(voice != null, "sound plays at the effect's start")
	_check(voice != null and voice.global_position == Vector2(40, 30), "sound plays where the effect is")
	_check(voice != null and voice.pitch_scale == 1.0 and voice.volume_db == 0.0, "no jitter unless asked")

	# jitter stays inside its range and varies between plays
	var pitches := {}
	var spread := SoundPool.settings({"stream": thud, "volume_db": -6.0, "volume_jitter": 2.0, "pitch_jitter": 0.1})
	var in_range := true
	for i in 12:
		var v: AudioStreamPlayer2D = AnvilFX.sounds().play(spread, Vector2.ZERO)
		in_range = in_range and absf(v.volume_db + 6.0) <= 2.0 and absf(v.pitch_scale - 1.0) <= 0.1 + 1e-6
		pitches[v.pitch_scale] = true
	_check(in_range, "volume and pitch jitter stay in range")
	_check(pitches.size() > 1, "jitter varies between plays")

	# a burst past the cap reuses voices rather than building more
	for i in SoundPool.MAX_VOICES * 2:
		AnvilFX.sounds().play(spread, Vector2.ZERO)
	_check(AnvilFX.sounds().voice_count() == SoundPool.MAX_VOICES, "voices capped at MAX_VOICES")

	# timed to a named event: silent at the start, plays when the effect emits it
	var late := _clip()
	var effect := AnvilFX.spawn("shell-impact", Vector2(7, 9), {"sound": {"stream": late, "on": "finished"}})
	effect.free_when_finished = false   # keep it, so its position can be read when the event comes
	await _frames(2)
	_check(_voice_with(late) == null, "event sound waits for its event")
	await effect.finished
	await _frames(2)
	var late_voice: Node = _voice_with(late)
	_check(late_voice != null and late_voice.global_position == Vector2(7, 9), "event sound plays on its event")
	effect.queue_free()

	# timed to an effect.json event ("impact" on shell-impact): plays when the effect reaches that frame
	var on_impact := _clip()
	var hit := AnvilFX.spawn("shell-impact", Vector2(3, 4), {"sound": {"stream": on_impact, "on": "impact"}})
	hit.free_when_finished = false
	var heard_at_event := [false]
	hit.event.connect(func(name: String) -> void:
		if name == "impact":
			heard_at_event[0] = true)
	_check(_voice_with(on_impact) == null, "impact sound waits for the impact frame")
	await hit.finished
	await _frames(2)
	_check(heard_at_event[0] and _voice_with(on_impact) != null, "impact sound plays on the impact event")
	hit.queue_free()

	# an unknown event falls back to the start
	var fallback := _clip()
	AnvilFX.spawn("shell-impact", Vector2.ZERO, {"sound": {"stream": fallback, "on": "no_such_event"}})
	await _frames(2)
	_check(_voice_with(fallback) != null, "unknown event plays at the start")

	# a pooled effect released before its event leaves no sound hook for its next user
	var pooled := AnvilFX.spawn("shell-impact", Vector2.ZERO,
			{"pool": true, "loop": true, "sound": {"stream": _clip(), "on": "finished"}})
	AnvilFX.release(pooled)
	_check(pooled.finished.get_connections().size() == 1, "pool drops a pending sound hook on release")

	await _check_3d()

	print("sound tests: %s" % ("all passed" if _failures == 0 else "%d failed" % _failures))
	quit(1 if _failures else 0)


func _check_settings() -> void:
	var clip := _clip()
	var bare := SoundPool.settings(clip)
	_check(bare["stream"] == clip and bare["on"] == "start" and bare["pitch"] == 1.0, "bare stream gets defaults")
	var full := SoundPool.settings({"stream": clip, "volume_db": -3.0, "bus": "SFX", "on": "finished"})
	_check(full["volume_db"] == -3.0 and full["bus"] == "SFX" and full["on"] == "finished", "dictionary keys kept")
	_check(SoundPool.settings({"volume_db": 1.0}).is_empty(), "no stream is refused")
	_check(SoundPool.jitter(0.0, 2.0, 1.0) == 2.0 and SoundPool.jitter(0.0, 2.0, -5.0) == -2.0, "jitter clamps the roll")


## spawn3d(): the same option on AudioStreamPlayer3D voices, kept apart from the 2D ones.
func _check_3d() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	current_scene = stage
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.current = true
	var voices_2d: int = AnvilFX.sounds().voice_count()

	var boom := _clip()
	AnvilFX.spawn3d("shell-impact", Vector3(1, 2, 3), {"sound": boom})
	await _frames(2)
	var voice: Node = _voice_with(boom)
	_check(voice is AudioStreamPlayer3D, "3D spawn plays on an AudioStreamPlayer3D")
	_check(voice is AudioStreamPlayer3D and voice.global_position == Vector3(1, 2, 3), "3D sound plays where the effect is")
	_check(AnvilFX.sounds().voice_count(true) == 1 and AnvilFX.sounds().voice_count() == voices_2d,
			"3D voices are counted apart from the 2D ones")

	var thump := _clip()
	for i in SoundPool.MAX_VOICES + 4:
		AnvilFX.sounds().play(SoundPool.settings(thump), Vector3.ZERO)
	_check(AnvilFX.sounds().voice_count(true) == SoundPool.MAX_VOICES, "3D voices capped at MAX_VOICES")

	var on_impact := _clip()
	var hit := AnvilFX.spawn3d("shell-impact", Vector3(4, 0, -2), {"sound": {"stream": on_impact, "on": "impact"}})
	hit.free_when_finished = false
	_check(_voice_with(on_impact) == null, "3D impact sound waits for the impact frame")
	await hit.finished
	await _frames(2)
	var impact_voice: Node = _voice_with(on_impact)
	_check(impact_voice is AudioStreamPlayer3D and impact_voice.global_position == Vector3(4, 0, -2),
			"3D impact sound plays on the impact event, where the effect is")
	hit.queue_free()

	var pooled := AnvilFX.spawn3d("shell-impact", Vector3.ZERO,
			{"pool": true, "loop": true, "sound": {"stream": _clip(), "on": "impact"}})
	AnvilFX.release(pooled)
	_check(pooled.event.get_connections().is_empty(), "pool drops a pending 3D sound hook on release")
