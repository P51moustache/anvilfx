extends RefCounted
## One shared node of a kind under the scene tree's root (Juice, SoundPool). The node is added at the end of the
## frame (the root may be busy adding children), so until then it is remembered in the root's metadata: a second
## call in the same frame gets the same node instead of making a twin.


## The node named `node_name` under `tree`'s root, made from `script_path` and added the first time.
static func of(tree: SceneTree, node_name: String, script_path: String) -> Node:
	var found := tree.root.get_node_or_null(node_name)
	if found:
		return found
	# has_meta first: get_meta with a null default still prints an error when the key is missing
	var pending: Variant = tree.root.get_meta(node_name) if tree.root.has_meta(node_name) else null
	if is_instance_valid(pending) and not (pending as Node).is_queued_for_deletion():
		return pending
	var made: Node = load(script_path).new()
	made.name = node_name
	tree.root.set_meta(node_name, made)
	tree.root.add_child.call_deferred(made)
	return made
