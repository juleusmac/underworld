extends SceneTree

# Offline Static Geometry Pre-Baker for West Oakland Acorn Representative Block.
# Builds all batched ArrayMeshes, MultiMeshInstance3Ds, and TerrainCollision ONCE
# and saves a pre-baked native scene (.tscn) so runtime loading skips JSON parsing
# and SurfaceTool extrusion entirely.

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/world/oakland/west_oakland_acorn_production_block.tscn")
	if packed == null:
		printerr("BAKE_FAIL: Could not load source scene")
		quit(2)
		return
	var inst := packed.instantiate()
	root.add_child(inst)
	await process_frame

	# Detach build script so baked scene loads static meshes directly with zero runtime build!
	inst.set_script(null)
	_set_owner_recursive(inst, inst)

	var out_packed := PackedScene.new()
	var err := out_packed.pack(inst)
	if err != OK:
		printerr("BAKE_PACK_FAIL err=" + str(err))
		quit(3)
		return
	var out_path := "res://scenes/world/oakland/west_oakland_acorn_production_baked.scn"
	err = ResourceSaver.save(out_packed, out_path)
	if err != OK:
		printerr("BAKE_SAVE_FAIL err=" + str(err))
		quit(4)
		return
	print("PREBAKED_SCENE_OK: " + out_path)
	inst.queue_free()
	await process_frame
	quit(0)

func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		_set_owner_recursive(c, owner_node)
