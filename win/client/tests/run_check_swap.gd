extends RefCounted
## Helper for run_check.gd: replaces the running SceneTree's script with the
## check script from outside that script's own call stack.

static func swap(tree: SceneTree, check: Script) -> void:
	# Attaching the script already runs its _init().
	tree.set_script(check)
	if tree.has_method("_initialize"):
		tree.call("_initialize")
