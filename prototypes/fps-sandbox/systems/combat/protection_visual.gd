extends Node3D

const PROTECTION_COLOR := Color(0.25, 0.88, 1.0, 1.0)

var _label: Label3D


func _ready() -> void:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.47
	mesh.outer_radius = 0.53
	mesh.rings = 24
	mesh.ring_segments = 8
	ring.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = PROTECTION_COLOR
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.06
	add_child(ring)
	_label = Label3D.new()
	_label.text = "IMMUNITÉ"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 48
	_label.outline_size = 10
	_label.pixel_size = 0.004
	_label.modulate = PROTECTION_COLOR
	add_child(_label)
	hide()


func set_protected(active: bool, height: float) -> void:
	_label.position.y = height + 0.28
	visible = active
