extends SceneTree
const MODEL: PackedScene=preload("res://assets/characters/human/human_foundation.glb")
const Roots=preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
func _initialize() -> void:
	var model: Node3D=MODEL.instantiate()
	var body: MeshInstance3D=model.find_child("HumanBody",true,false)
	var roots:=Roots.new()
	if not roots.build(body.mesh,Roots.CANONICAL_COUNT):
		printerr("Cannot sample canonical scalp")
		model.free()
		quit(1)
		return
	var path: String=OS.get_environment("OSTRAVON_SCALP_OUTPUT")
	if not path.is_absolute_path():
		printerr("Explicit output path required")
		model.free()
		quit(1)
		return
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		model.free()
		quit(1)
		return
	file.store_string(JSON.stringify(roots.to_dictionary(),"",true,true)+"\n")
	var result: Error=file.get_error()
	file.close()
	print("Scalp table ",roots.weights.size()," roots; mesh signature ",Roots.fingerprint(body.mesh))
	model.free()
	quit(0 if result==OK else 1)
