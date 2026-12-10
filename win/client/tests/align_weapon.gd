extends SceneTree
## Re-orients a side-view weapon model (sights up +Y) to the
## held-weapon convention used by the client: barrel along +Y, sights toward -Z,
## grip at the origin. The grip sits `grip` of the way from the rear along the
## barrel axis and `bore` of the way up the body.
## Meshy exports from a muzzle-right concept put the muzzle toward -X, so pass
## `flip` for them; without it the muzzle is assumed at +X.
## Args after --: <source.glb> <destination.glb> <grip 0-1> [bore 0-1] [flip]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var source: String = args[0]
	var destination: String = args[1]
	var grip := float(args[2])
	var bore := float(args[3]) if args.size() > 3 else 0.55
	var flip := args.size() > 4 and args[4] == "flip"
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(source, state) != OK:
		push_error("Could not read %s" % source)
		quit(1)
		return
	var model := document.generate_scene(state) as Node3D
	var bounds := _bounds(model, Transform3D.IDENTITY)
	var low := bounds.position
	var high := bounds.end
	var anchor := Vector3(
		lerpf(high.x, low.x, grip) if flip else lerpf(low.x, high.x, grip),
		lerpf(low.y, high.y, bore),
		bounds.get_center().z)
	# Columns: source +X -> +Y (barrel), source +Y -> -Z (sights), +Z -> -X.
	var basis := Basis(Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0))
	if flip:
		basis = Basis(Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0))
	var root := Node3D.new()
	root.name = destination.get_file().get_basename()
	var holder := Node3D.new()
	holder.name = "Aligned"
	root.add_child(holder)
	holder.transform = Transform3D(basis, basis * -anchor)
	holder.add_child(model)
	_own(model, root)
	var out_document := GLTFDocument.new()
	var out_state := GLTFState.new()
	out_document.append_from_scene(root, out_state)
	var error := out_document.write_to_filesystem(out_state, destination)
	var aligned := _bounds(root, Transform3D.IDENTITY)
	print("%s -> %s grip=%.2f bore=%.2f size=%s error=%s" % [source.get_file(), destination.get_file(), grip, bore, aligned.size.snapped(Vector3.ONE * 0.01), error_string(error)])
	quit(0 if error == OK else 1)

func _own(node: Node, owner: Node) -> void:
	for child in node.get_children():
		child.owner = owner
		_own(child, owner)
	node.owner = owner if node != owner else null

func _bounds(node: Node, parent: Transform3D) -> AABB:
	var transform := parent * (node as Node3D).transform if node is Node3D else parent
	var result := AABB()
	var started := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		result = transform * (node as MeshInstance3D).mesh.get_aabb()
		started = true
	for child in node.get_children():
		var inner := _bounds(child, transform)
		if inner.size != Vector3.ZERO:
			result = inner if not started else result.merge(inner)
			started = true
	return result
