@tool
extends RefCounted
## Paid packs to try before buying. A trial pack is a low-resolution copy of a paid pack that ships inside the addon
## (addons/anvilfx/trials/<slug>/, made from a built pack): its index.json and every effect.json carry
## "trial": {store, price, pack}. The dock lists its effects after the project's own, as locked cards with a Buy
## button; adding one to a scene works as for any effect, and the effect wears the "AnvilFX trial" mark
## (trial_mark.gd). Once the real pack is installed (res://effects/<slug>/), its trial is no longer listed.
##
## Trial effects are for the editor and Play: they are not in the game's pack list (pack_manifest.gd walks outside
## addons/ only), so AnvilFX.spawn() never finds them, and trial_export.gd leaves their files out of an export.
## Pure data, tested headless.

const Library = preload("library.gd")
const ROOT = "res://addons/anvilfx/trials"
## Same tags as the dock's other links (dock.gd LINK_TAG), so weekly_numbers.mjs counts trial buys with them.
const UTM = "utm_source=dock&utm_medium=plugin&utm_campaign=anvilfx&utm_content=trial-%s"   # which dock button sent the visit


## Every effect of the trial packs under `root` whose pack is not among the installed ones (`owned`: index.json paths,
## as Library.index_files gives them), in pack order. Each entry is a Library entry plus "trial".
static func entries(owned: PackedStringArray, root: String = ROOT) -> Array:
	var installed := {}
	for index_path in owned:
		installed[index_path.get_base_dir().get_file()] = true
	var out: Array = []
	for index_path in Library.index_files(root):
		var trial := _trial(index_path)
		if trial.is_empty() or installed.has(trial["pack"]):
			continue
		for entry in Library.from_indexes(PackedStringArray([index_path])):
			entry["trial"] = trial
			out.append(entry)
	return out


## The entry's trial: {store, price, pack}; empty for an effect the project owns.
static func of(entry: Dictionary) -> Dictionary:
	return entry.get("trial", {})


static func is_trial(entry: Dictionary) -> bool:
	return not of(entry).is_empty()


## The pack's store page, tagged with the dock button (`source`) that opened it so visits from the tab can be told
## apart from the rest.
static func store_url(entry: Dictionary, source: String) -> String:
	var store := String(of(entry).get("store", ""))
	if store == "":
		return ""
	return store + ("&" if "?" in store else "?") + UTM % source.uri_encode()


## "Buy pack  ·  $2.99": the Buy button's words.
static func buy_label(entry: Dictionary) -> String:
	var price := String(of(entry).get("price", ""))
	return "Buy pack" + ("  ·  " + price if price != "" else "")


static func _trial(index_path: String) -> Dictionary:
	var index = JSON.parse_string(FileAccess.get_file_as_string(index_path))
	if not index is Dictionary or not index.get("trial") is Dictionary:
		return {}
	var trial: Dictionary = index["trial"]
	if String(trial.get("store", "")) == "":
		return {}
	trial["pack"] = String(trial.get("pack", index_path.get_base_dir().get_file()))
	return trial
