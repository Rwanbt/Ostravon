extends Node3D

@export var player_weapon: GunplayWeapon

func _ready() -> void:
	if player_weapon:
		for node in get_children():
			if node is GunplayDummy:
				node.config = player_weapon.config
	for marker in $Targets.get_children():
		var plate := GunplayHitbox.new()
		marker.add_child(plate)
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.29
		shape.shape = sphere
		plate.add_child(shape)
	_build_surface_samples()


func _build_surface_samples() -> void:
	# Four solid, labelled targets on the unused far side of the existing deck.
	var ids: Array[StringName] = [&"concrete", &"metal", &"wood", &"glass"]
	for index in ids.size():
		var id := ids[index]
		var body := StaticBody3D.new()
		body.name = "Surface_%s" % id
		body.set_meta(CombatSurface.META, id)
		add_child(body)
		body.position = Vector3(-20.0 - index * 6.0, 1.25, -10.6)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.5, 2.5, 0.18)
		shape.shape = box
		body.add_child(shape)
		var view := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = box.size
		var material := StandardMaterial3D.new()
		material.albedo_color = CombatSurface.tint(id)
		mesh.material = material
		view.mesh = mesh
		body.add_child(view)
		var label := Label3D.new()
		label.text = ["Béton", "Métal", "Bois", "Verre"][index]
		label.position = Vector3(0, 1.55, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 48
		label.pixel_size = 0.008
		body.add_child(label)
