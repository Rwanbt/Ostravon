extends Node3D

@export var player_weapon: GunplayWeapon


func _ready() -> void:
	if player_weapon:
		for node in get_children():
			if node is GunplayDummy:
				node.config = player_weapon.config
	for marker in $Targets.get_children():
		# Distance labels are not target geometry.
		if not marker is MeshInstance3D:
			continue
		var plate := LabReactiveTarget.new()
		marker.add_child(plate)
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.29
		shape.shape = sphere
		plate.add_child(shape)
	if player_weapon:
		player_weapon.statistics_reset.connect(reset_targets)
	$RangeDeck.set_meta(CombatSurface.META, &"concrete")
	$Backstop.set_meta(CombatSurface.META, &"concrete")
	for cover in [$LowCover, $HighCover, $StrafeCover, $Divider]:
		cover.set_meta(CombatSurface.META, &"metal")
	_build_surface_samples()
	var physics_course := LabWorldPhysics.new()
	physics_course.name = "WorldPhysics"
	add_child(physics_course)


func _build_surface_samples() -> void:
	# Preserve the four firing lanes: the extra samples use the opposite edge.
	for index in CombatSurface.SAMPLES.size():
		var id := CombatSurface.SAMPLES[index]
		var data := CombatSurface.profile(id)
		var body := StaticBody3D.new()
		body.name = "Surface_%s" % id
		body.set_meta(CombatSurface.META, id)
		body.physics_material_override = CombatSurface.physics_material(id)
		add_child(body)
		body.position = Vector3(-4.0 - (index % 15) * 3.2, 1.25, -10.6 if index < 15 else 10.6)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.5, 2.5, 0.18)
		shape.shape = box
		body.add_child(shape)
		var view := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = box.size
		mesh.material = CombatSurface.visual_material(id)
		view.mesh = mesh
		body.add_child(view)
		var label := Label3D.new()
		label.text = "%s\nF %.2f · R %.2f" % [data["label"], data["friction"], data["bounce"]]
		label.position = Vector3(0, 1.55, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 48
		label.pixel_size = 0.008
		body.add_child(label)


func reset_targets() -> void:
	for marker in $Targets.get_children():
		for child in marker.get_children():
			if child is LabReactiveTarget:
				child.reset_target()
