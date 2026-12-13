extends SceneTree

const LOCAL_FOG := preload("res://systems/lighting/cinematic_local_fog.gd")
const PATH := NodePath("CinematicLocalFog")
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, label: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.000001


func _run() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	parent.position = Vector3(25.0, 10.0, 3.0)
	parent.rotation.y = 0.75
	parent.scale = Vector3(2.0, 2.0, 2.0)
	var other := Node3D.new()
	other.name = "Unrelated"
	parent.add_child(other)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.fog_enabled = true
	environment.fog_density = 0.015
	environment.volumetric_fog_enabled = false
	world.environment = environment
	parent.add_child(world)
	_test_profiles(parent)
	_test_validation(parent)
	_test_clear(parent, other)
	_expect(environment.fog_enabled and _near(environment.fog_density, 0.015) and not environment.volumetric_fog_enabled, "Global fog and environment untouched")
	_test_detached()
	parent.queue_free()
	await process_frame
	print("Cinematic local fog: %d passed, %d failed." % [checks - failed, failed])
	quit(0 if failed == 0 else 1)


func _test_profiles(parent: Node3D) -> void:
	var profiles := LOCAL_FOG.valley_profiles()
	_expect(LOCAL_FOG.apply(parent, profiles), "Valley profiles apply")
	var group := parent.get_node_or_null(PATH) as Node3D
	_expect(group != null and group.get_child_count() == 3, "Three native local fog volumes")
	if group == null or group.get_child_count() != 3:
		return
	_expect(group.global_transform.is_equal_approx(Transform3D.IDENTITY), "World coordinates ignore parent transform")
	for index in range(3):
		var volume := group.get_child(index) as FogVolume
		var material := volume.material as FogMaterial
		_expect(volume.shape == RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID and volume.global_position.is_equal_approx(profiles[index]["position"]) and volume.size.is_equal_approx(profiles[index]["size"]), "Native ellipsoid %d at authored world size and position" % index)
		_expect(material != null and material.density > 0.0 and material.density < 0.003 and material.edge_fade > 0.0 and material.emission.is_equal_approx(Color.BLACK), "Subtle non-emissive haze %d" % index)
	var replacement := [{"position": Vector3(2.0, 3.0, -50.0), "size": Vector3(10.0, 4.0, 20.0), "shape": "box", "density": 0.003, "strength": 0.5, "edge_fade": 0.75, "height_falloff": 0.2, "albedo": Color(0.4, 0.5, 0.6)}]
	_expect(LOCAL_FOG.apply(parent, replacement), "Replace with authored box")
	var current := parent.get_node_or_null(PATH) as Node3D
	_expect(current != group and current.get_child_count() == 1 and group.get_parent() == null, "Reapply replaces without duplication")
	var box := current.get_child(0) as FogVolume
	var box_material := box.material as FogMaterial
	_expect(box.shape == RenderingServer.FOG_VOLUME_SHAPE_BOX and box.global_position.is_equal_approx(replacement[0]["position"]), "Native box placement")
	_expect(_near(box_material.density, 0.0015) and _near(box_material.edge_fade, 0.75) and _near(box_material.height_falloff, 0.2), "Reusable strength and native falloff")
	_expect(box_material.albedo.is_equal_approx(Color(0.4, 0.5, 0.6)), "Authored scattering color")


func _test_validation(parent: Node3D) -> void:
	var previous := parent.get_node(PATH)
	var invalid := [
		null, {}, {"position": Vector3(INF, 0.0, 0.0), "size": Vector3.ONE},
		{"position": Vector3.ZERO, "size": Vector3.ZERO},
		{"position": Vector3.ZERO, "size": Vector3(1001.0, 2.0, 2.0)},
		{"position": Vector3.ZERO, "size": Vector3.ONE, "shape": "world"},
		{"position": Vector3.ZERO, "size": Vector3.ONE, "density": NAN},
		{"position": Vector3.ZERO, "size": Vector3.ONE, "edge_fade": "invalid"},
		{"position": Vector3.ZERO, "size": Vector3.ONE, "albedo": Color(INF, 0.0, 0.0)},
	]
	for entry: Variant in invalid:
		_expect(not LOCAL_FOG.apply(parent, [LOCAL_FOG.valley_profiles()[0], entry]) and parent.get_node(PATH) == previous, "Invalid profile preserves prior group: %s" % str(entry))
	var excessive: Array = []
	excessive.resize(LOCAL_FOG.MAX_VOLUMES + 1)
	excessive.fill(LOCAL_FOG.valley_profiles()[0])
	_expect(not LOCAL_FOG.apply(parent, excessive) and parent.get_node(PATH) == previous, "Volume cap enforced transactionally")
	var bounded := [{"position": Vector3.ZERO, "size": Vector3.ONE, "density": 100.0, "strength": 100.0, "edge_fade": 2.0, "height_falloff": -1.0, "albedo": Color(2.0, -1.0, 0.5)}]
	_expect(LOCAL_FOG.apply(parent, bounded), "Finite strengths bounded")
	var material := (parent.get_node(PATH).get_child(0) as FogVolume).material as FogMaterial
	_expect(_near(material.density, LOCAL_FOG.MAX_DENSITY) and _near(material.edge_fade, 1.0) and _near(material.height_falloff, 0.0) and material.albedo.is_equal_approx(Color(1.0, 0.0, 0.5)), "All material controls clamped")


func _test_clear(parent: Node3D, other: Node3D) -> void:
	_expect(LOCAL_FOG.apply(parent, [], false) and not parent.has_node(PATH), "Disable clears owned group")
	_expect(LOCAL_FOG.apply(parent, LOCAL_FOG.valley_profiles()), "Reenable after disable")
	_expect(LOCAL_FOG.apply(parent, LOCAL_FOG.valley_profiles(), true, false) and not parent.has_node(PATH), "Non-Forward+ fallback removes native fog")
	_expect(LOCAL_FOG.apply(parent, LOCAL_FOG.valley_profiles()), "Reenable after fallback")
	LOCAL_FOG.clear(parent)
	LOCAL_FOG.clear(parent)
	_expect(not parent.has_node(PATH) and other.get_parent() == parent, "Idempotent teardown preserves unrelated nodes")
	var collision := Node3D.new()
	collision.name = LOCAL_FOG.CONTAINER_NAME
	parent.add_child(collision)
	_expect(not LOCAL_FOG.apply(parent, LOCAL_FOG.valley_profiles()), "Refuse unrelated name collision")
	LOCAL_FOG.clear(parent)
	_expect(parent.get_node(PATH) == collision, "Clear preserves unowned node")
	_expect(not LOCAL_FOG.apply(null, LOCAL_FOG.valley_profiles()), "Null parent rejected")


func _test_detached() -> void:
	var parent := Node3D.new()
	parent.position = Vector3(30.0, 0.0, 0.0)
	var profiles := LOCAL_FOG.valley_profiles()
	_expect(LOCAL_FOG.apply(parent, profiles), "Detached scene can author volumes")
	root.add_child(parent)
	var group := parent.get_node(PATH) as Node3D
	var volume := group.get_child(0) as FogVolume
	_expect(volume.global_position.is_equal_approx(profiles[0]["position"]), "Detached scene preserves world position after entering tree")
	parent.queue_free()
