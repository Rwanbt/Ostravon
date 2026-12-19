extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://world/valley/valley_expedition.tscn")
	await scene_changed
	var lab := current_scene
	for frame in range(6):
		await physics_frame
	var frame := lab.get_node("ValleyRefuge") as Node3D
	for node: Node in frame.find_children("*", "Node3D", true, false):
		if str(node.name).contains("door") or str(node.name).contains("entree"):
			var n3 := node as Node3D
			print("DOOR ", frame.get_path_to(n3), " pos=", n3.position, " rot_deg=", n3.rotation_degrees)
			for child: Node in n3.get_children():
				if child is CollisionShape3D:
					var cs := child as CollisionShape3D
					print("   shape ", cs.name, " pos=", cs.position, " rot_deg=", cs.rotation_degrees)
	quit(0)
