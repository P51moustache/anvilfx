@tool
extends EditorExportPlugin
## Leaves the trial packs (addons/anvilfx/trials/, dock/trials.gd) out of every export: they are for trying a paid
## pack in the editor and in Play, not for shipping, and a free install should not grow a game by their megabyte.
## A scene that still holds a trial effect gets a warning naming it, since that effect will be missing in the game.

const Trials = preload("dock/trials.gd")
const TRIAL_PREFIX = Trials.ROOT + "/"


func _get_name() -> String:
	return "AnvilFXTrials"


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if path.begins_with(TRIAL_PREFIX):
		skip()
	elif path.get_extension() == "tscn" and uses_trial(FileAccess.get_file_as_string(path)):
		push_warning("AnvilFX: %s holds a trial effect, which is left out of the export. Buy its pack to ship it." % path)


## Whether a scene's text names a file of a trial pack.
static func uses_trial(scene_text: String) -> bool:
	return TRIAL_PREFIX in scene_text
