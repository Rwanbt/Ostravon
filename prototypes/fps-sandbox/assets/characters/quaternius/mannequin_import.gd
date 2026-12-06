@tool
extends EditorScenePostImport

func _post_import(scene: Node) -> Object:
	var chest := scene.find_child("FpsChest", true, false) as MeshInstance3D
	if chest:
		chest.hide()
	return scene
