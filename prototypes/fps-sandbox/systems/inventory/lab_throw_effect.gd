extends Node3D


func play(smoke: bool) -> void:
	name = "SmokeCloud" if smoke else "LabBurst"
	var lifetime := 10.0 if smoke else 1.4
	if not smoke:
		var light := OmniLight3D.new()
		light.light_color = Color("ffae60")
		light.omni_range = 9.0
		light.light_energy = 15.0
		light.position.y = 0.6
		add_child(light)
		create_tween().tween_property(light, "light_energy", 0.0, 0.32)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var radial := GradientTexture2D.new()
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5, 0.5)
	radial.fill_to = Vector2(1, 0.5)
	radial.gradient = Gradient.new()
	radial.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	material.albedo_texture = radial
	quad.material = material
	for index in (46 if smoke else 25):
		_puff(quad, index, smoke, lifetime)
	create_tween().tween_callback(queue_free).set_delay(lifetime)


func _puff(quad: QuadMesh, index: int, smoke: bool, lifetime: float) -> void:
	var puff := MeshInstance3D.new()
	puff.mesh = quad
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tint := quad.material.duplicate() as StandardMaterial3D
	puff.material_override = tint
	tint.albedo_color = Color.from_hsv(0.57, 0.06, randf_range(0.48, 0.8), 0.78) if smoke else Color(4, 1.6, 0.35)
	add_child(puff)
	puff.scale = Vector3.ONE * 0.05
	var direction := Vector3.RIGHT.rotated(Vector3.UP, index * 2.4)
	var target := direction * randf_range(0.2, 2.6) + Vector3.UP * randf_range(0.1, 2.4)
	var tween := create_tween().set_parallel()
	var rise := randf_range(1.2, 3.2) if smoke else 0.42
	tween.tween_property(puff, "position", target, rise).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(puff, "scale", Vector3.ONE * (4.2 if smoke else 1.9), rise)
	if not smoke:
		tween.tween_property(tint, "albedo_color", Color(0.16, 0.12, 0.1), 0.42)
	var fade := 3.0 if smoke else 0.95
	tween.tween_property(puff, "transparency", 1.0, fade).set_delay(lifetime - fade)
