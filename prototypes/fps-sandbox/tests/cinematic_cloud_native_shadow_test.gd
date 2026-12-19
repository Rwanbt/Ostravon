extends SceneTree

const Native := preload("res://systems/lighting/cinematic_cloud_native_shadow.gd")
const Field := preload("res://systems/lighting/cinematic_cloud_field.gd")
var checks := 0
var failures := 0
var invalid_height := false


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, label: String) -> void:
	checks += 1
	failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])


func _height(x: float, z: float) -> float:
	return INF if invalid_height else 0.01 * x + 0.02 * z


func _run() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	parent.position = Vector3(30.0, 5.0, 40.0)
	parent.rotation.y = 0.7
	var image := Image.create_from_data(2, 2, false, Image.FORMAT_R8, PackedByteArray([0, 64, 128, 255]))
	var texture := ImageTexture.create_from_image(image)
	var native := Native.new()
	_expect(not native.start(parent, texture, 0.0, 210.0), "Invalid period rejected")
	_expect(not native.start(parent, texture, 1600.0, 210.0, Callable(), Vector2.ZERO, 6), "Excessive radius rejected")
	_expect(native.start(parent, texture, 1600.0, 210.0, _height, Vector2.ZERO, 1, 8), "Start tiled casters")
	var group := parent.get_node_or_null("CinematicNativeCloudShadows") as Node3D
	if group == null:
		quit(1)
		return
	_expect(group.get_child_count() == 9 and not group.visible, "Nine tiles, initially disabled")
	_expect(group.global_transform.is_equal_approx(Transform3D.IDENTITY), "World-space placement independent of parent")
	var first := group.get_child(0) as MeshInstance3D
	var shared_mesh := first.mesh
	var shared_material := first.material_override
	var valid := true
	for child: MeshInstance3D in group.get_children():
		var p := child.global_position
		var highest := _height(p.x + 16.0, p.z + 16.0)
		valid = valid and child.mesh == shared_mesh and child.material_override == shared_material
		valid = valid and child.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		valid = valid and child.layers == 8 and child.custom_aabb.size.y >= 4.0
		valid = valid and absf(p.y - highest - 10.0) < 0.0001
	_expect(valid, "Shared resources, shadow-only masks, conservative bounds and sampled terrain clearance")
	_expect((shared_mesh as PlaneMesh).size == Vector2(32.0, 32.0), "Overlapped finite 32m tiles on 24m pitch")
	_expect(native.update(Vector3(1.0, 2.0, -1.0), 0.43, Vector2(0.1, 0.2)), "Update shared sun, coverage and phase")
	var slice := Image.create_from_data(2, 2, false, Image.FORMAT_R8, PackedByteArray([0, 64, 128, 255]))
	var volume := ImageTexture3D.new()
	_expect(volume.create(Image.FORMAT_R8,2,2,2,false,[slice,slice])==OK, "Fixture volume created")
	_expect(native.set_volume(volume,160.0,100.0) and native.state().volume_enabled, "Volume projection enabled")
	_expect(shared_material.get_shader_parameter("cloud_volume")==volume and group.get_child(0)==first, "Volume and existing casters reused")
	_expect(not native.set_volume(volume,160.0,-1.0) and native.state().volume_enabled, "Invalid slab rejected atomically")
	_expect(native.set_volume(volume,160.0,100.0,true) and native.state().sculpted, "Sculpted volume enabled")
	_expect(native.set_volume(volume,160.0,100.0) and not native.state().sculpted, "Legacy volume restored")
	_expect(native.set_volume(null) and not native.state().volume_enabled, "Reference projection restored")
	_expect(group.visible, "Valid sun enables casters")
	_expect(native.set_geometry(texture,9600.0,900.0) and native.state().period==9600.0 and group.get_child(0)==first,"Atmospheric geometry reuses casters")
	_expect(not native.set_geometry(texture,1600.0,0.0) and native.state().altitude==900.0,"Reject plane below casters atomically")
	_expect(native.set_geometry(texture,1600.0,210.0),"Restore original geometry")
	var ground := Vector3(12.0, 2.0, -4.0)
	var direction := Vector3(1.0, 2.0, -1.0)
	var proxy := ground + direction * ((10.0 - ground.y) / direction.y)
	var expected := Field.project_shadow_uv(ground, direction, 210.0, 1600.0, Vector2(0.1, 0.2))
	_expect(native.proxy_uv(proxy).is_equal_approx(expected), "Proxy UV equals direct ground-to-cloud projection")
	_expect(not native.update(Vector3.ZERO, 0.5, Vector2.ZERO) and group.visible, "Invalid update preserves state")
	_expect(native.update(Vector3.DOWN, 0.43, Vector2.ZERO) and not group.visible, "Night hides casters")
	_expect(native.update(Vector3.UP, 0.0, Vector2.ZERO) and not group.visible, "Zero coverage hides casters")
	_expect(native.update(Vector3.UP, 0.43, Vector2.ZERO, false) and not group.visible, "Explicit disable")
	_expect(native.recenter(Vector2(5.0, 5.0)) and group.get_child(0) == first, "No recreation within tile")
	_expect(native.recenter(Vector2(26.0, -24.0)) and group.get_child(0) == first and native.state()["center"] == Vector2(24.0, -24.0), "Recenter reuses tile objects")
	_expect(first.global_position.x == 0.0 and first.global_position.z == -48.0, "Recenter positions match snapped grid")
	invalid_height = true
	_expect(not native.recenter(Vector2(100.0, 100.0)) and native.state()["center"] == Vector2(24.0, -24.0), "Invalid terrain callback preserves layout")
	invalid_height = false
	native.stop()
	native.stop()
	_expect(not native.state()["active"] and parent.get_child_count() == 0, "Idempotent teardown")
	_expect(native.start(parent, texture, 1600.0, 210.0), "Restart flat default")
	_expect(native.state()["tile_count"] == 49, "Default bounded 49 tiles")
	native.stop()
	parent.free()
	print("Cinematic native cloud shadow: %d passed, %d failed." % [checks - failures, failures])
	quit(0 if failures == 0 else 1)
