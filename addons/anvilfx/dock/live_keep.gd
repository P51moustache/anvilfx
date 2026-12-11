@tool
extends RefCounted
## Live tuning's Keep, as text: a script's source with the values tuned on one spawn site written into the options of
## its AnvilFX.spawn() (or spawn3d()) call. The site's line (live/live_tune.gd's report) points into the call; the
## call's options literal gets each value set, added, or made when it has none. Only the call's own lines change and
## no line is added, so every other site's line number stays right. Pure: live_keep_writer.gd reads and writes.

const SpawnCode = preload("spawn_code.gd")

## How far above the site's line a call may start: the stack can name the last line of a call spread over several.
const LINES_ABOVE = 12
## AnvilFX.spawn( or AnvilFX.spawn3d(, the calls Keep writes into.
const CALL_PATTERN = "AnvilFX\\s*\\.\\s*spawn(3d)?\\s*\\("
const OPENERS = "([{"
const CLOSERS = ")]}"


## `text` with `values` ({option: value}) written into the spawn call of `what` (the site's label) that line `line`
## (1-based) belongs to. Returns {"text": new source, "lines": [0-based lines changed], "error": words for the
## developer, "" when it worked}.
static func rewrite(text: String, line: int, what: String, values: Dictionary) -> Dictionary:
	var call := _find_call(text, line, what)
	if call.is_empty():
		return _failed("No AnvilFX.spawn() call at line %d." % line)
	var args: Array = call["args"]
	if args.size() < 2:
		return _failed("The spawn call at line %d has no position to put options after." % line)
	var out := text
	if args.size() == 2:
		out = _insert(out, int(args[1]["last"]) + 1, ", {%s}" % ", ".join(_pairs(values)))
	else:
		var options: Dictionary = args[2]
		if options["first"] < 0 or text[options["first"]] != "{":
			return _failed("Its options are not written out in the call (%s). Set %s in them." % [
					text.substr(options["first"], options["last"] - options["first"] + 1), ", ".join(_pairs(values))])
		out = _into_literal(out, int(options["first"]), values)
	return {"text": out, "lines": _changed_lines(text, out), "error": ""}


## A value as GDScript: 0.8, true, Color("ff8000ff"), Vector2(1, 0), "name".
static func literal(value: Variant) -> String:
	match typeof(value):
		TYPE_FLOAT:
			return SpawnCode._num(value)
		TYPE_INT:
			return str(value)
		TYPE_BOOL:
			return "true" if value else "false"
		TYPE_COLOR:
			return "Color(\"%s\")" % (value as Color).to_html()
		TYPE_VECTOR2:
			return "Vector2(%s, %s)" % [SpawnCode._num(value.x), SpawnCode._num(value.y)]
		TYPE_VECTOR3:
			return "Vector3(%s, %s, %s)" % [SpawnCode._num(value.x), SpawnCode._num(value.y), SpawnCode._num(value.z)]
	return "\"%s\"" % String(value).c_escape()


static func _failed(words: String) -> Dictionary:
	return {"text": "", "lines": [], "error": words}


static func _pairs(values: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for option in values:
		out.append("\"%s\": %s" % [option, literal(values[option])])
	return out


## The spawn call line `line` belongs to: one starting at most LINES_ABOVE lines before it and still open on it,
## the one spawning `what` first, else the nearest. Returns {"args": _spans()} or {}.
static func _find_call(text: String, line: int, what: String) -> Dictionary:
	var line_starts := _line_starts(text)
	if line < 1 or line > line_starts.size():
		return {}
	var from := int(line_starts[maxi(0, line - 1 - LINES_ABOVE)])
	var regex := RegEx.create_from_string(CALL_PATTERN)
	var best := {}
	for found in regex.search_all(text, from):
		var opened: int = found.get_end() - 1
		var starts := _line_of(line_starts, found.get_start()) + 1
		if starts > line:
			break
		var line_start := int(line_starts[starts - 1])
		if text.substr(line_start, found.get_start() - line_start).contains("#"):
			continue   # commented out
		var spans := _spans(text, opened)
		if spans.is_empty() or _line_of(line_starts, int(spans["end"])) + 1 < line:
			continue
		var matches := _first_arg_is(text, spans["args"], what)
		if best.is_empty() or matches or not best["matches"]:
			best = {"args": spans["args"], "matches": matches}
	return best


static func _first_arg_is(text: String, args: Array, what: String) -> bool:
	if args.is_empty() or args[0]["first"] < 0:
		return false
	var first := text.substr(args[0]["first"], args[0]["last"] - args[0]["first"] + 1)
	return first == "\"%s\"" % what or first == "'%s'" % what


## The top-level items between the bracket at `opened` and its closer: {"end": closer's index, "args": [{"first",
## "last"}]}, the indexes of each item's first and last code character (-1 for an empty one; comments and the
## whitespace around an item are not part of it). {} when the bracket never closes.
static func _spans(text: String, opened: int) -> Dictionary:
	var args := []
	var item := {"first": -1, "last": -1}
	var depth := 0
	var i := opened
	while i < text.length():
		var c := text[i]
		if c == "#":
			var line_end := text.find("\n", i)
			i = text.length() if line_end < 0 else line_end
			continue
		if c == "\"" or c == "'":
			var closes := _string_end(text, i)
			if depth >= 1:
				item = _grow(item, i, closes)
			i = closes + 1
			continue
		if OPENERS.contains(c):
			depth += 1
			if depth > 1:
				item = _grow(item, i, i)
		elif CLOSERS.contains(c):
			depth -= 1
			if depth == 0:
				if item["first"] >= 0 or not args.is_empty():
					args.append(item)
				return {"end": i, "args": args.filter(func(a: Dictionary) -> bool: return a["first"] >= 0)}
			item = _grow(item, i, i)
		elif c == "," and depth == 1:
			args.append(item)
			item = {"first": -1, "last": -1}
		elif depth >= 1 and not c in [" ", "\t", "\n", "\r", "\\"]:
			item = _grow(item, i, i)
		i += 1
	return {}


static func _grow(item: Dictionary, first: int, last: int) -> Dictionary:
	return {"first": item["first"] if item["first"] >= 0 else first, "last": last}


## The index of the quote closing the string that opens at `at` ("..." '...' or a triple-quoted one).
static func _string_end(text: String, at: int) -> int:
	var quote := text.substr(at, 3) if text.substr(at, 3) in ["\"\"\"", "'''"] else text[at]
	var i := at + quote.length()
	while i < text.length():
		if text[i] == "\\":
			i += 2
			continue
		if text.substr(i, quote.length()) == quote:
			return i + quote.length() - 1
		i += 1
	return text.length() - 1


## The options literal at `brace` with each of `values` set: an existing key's value replaced, a new one added
## after the last pair. Keys may be "quoted": or bare = (Lua style).
static func _into_literal(text: String, brace: int, values: Dictionary) -> String:
	var pairs: Array = _spans(text, brace)["args"]
	var adding := values.duplicate()
	var edits := []   # [from, to, words], applied from the end so earlier indexes stay right
	for pair in pairs:
		var split := _key_and_value(text, pair)
		if split.is_empty() or not adding.has(split["key"]):
			continue
		edits.append([split["value"], int(pair["last"]) + 1, literal(adding[split["key"]])])
		adding.erase(split["key"])
	if not adding.is_empty():
		var at := brace + 1 if pairs.is_empty() else int(pairs[-1]["last"]) + 1
		edits.append([at, at, ("" if pairs.is_empty() else ", ") + ", ".join(_pairs(adding))])
	edits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out := text
	for edit in edits:
		out = out.substr(0, edit[0]) + edit[2] + out.substr(edit[1])
	return out


## A pair's key and where its value starts: {"key", "value"}, or {} when it isn't a plain key.
static func _key_and_value(text: String, pair: Dictionary) -> Dictionary:
	var at: int = pair["first"]
	var key := ""
	if text[at] == "\"" or text[at] == "'":
		var closes := _string_end(text, at)
		key = text.substr(at + 1, closes - at - 1)
		at = closes + 1
	else:
		var name := RegEx.create_from_string("^[A-Za-z_][A-Za-z0-9_]*").search(text.substr(at, 64))
		if name == null:
			return {}
		key = name.get_string()
		at += key.length()
	while at <= int(pair["last"]) and text[at] in [" ", "\t"]:
		at += 1
	if at > int(pair["last"]) or not text[at] in [":", "="]:
		return {}
	at += 1
	while at <= int(pair["last"]) and text[at] in [" ", "\t", "\n", "\r"]:
		at += 1
	return {"key": key, "value": at}


static func _line_starts(text: String) -> PackedInt32Array:
	var starts := PackedInt32Array([0])
	var at := text.find("\n")
	while at >= 0:
		starts.append(at + 1)
		at = text.find("\n", at + 1)
	return starts


static func _line_of(line_starts: PackedInt32Array, index: int) -> int:
	return line_starts.bsearch(index, false) - 1 if index >= 0 else 0


static func _changed_lines(before: String, after: String) -> Array:
	var old := before.split("\n")
	var new := after.split("\n")
	var out := []
	for i in new.size():
		if i >= old.size() or old[i] != new[i]:
			out.append(i)
	return out


static func _insert(text: String, at: int, words: String) -> String:
	return text.substr(0, at) + words + text.substr(at)
