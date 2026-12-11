extends SceneTree
## Print every AnvilFX effect in the project without opening the editor: the ids AnvilFX.spawn() takes, which ones
## loop until freed, their size, length and named events. Run from the project folder:
##
##     godot --headless --path . -s addons/anvilfx/list_effects.gd
##     godot --headless --path . -s addons/anvilfx/list_effects.gd -- --json

const EffectList = preload("effect_list.gd")


func _initialize() -> void:
	var rows := EffectList.rows(EffectList.entries())
	print(EffectList.json(rows) if "--json" in OS.get_cmdline_user_args() else EffectList.text(rows))
	quit()
