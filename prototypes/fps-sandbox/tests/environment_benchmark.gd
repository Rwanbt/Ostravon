extends SceneTree

## Structural comparison of the original Movement Lab and the environment
## variant. GPU frame time cannot be measured with the headless dummy renderer;
## this reports the deterministic cost drivers instead: load time, node and CSG
## counts, effective materials, shadow-casting lights and post-processing.

const SCENES := {
	"Original": "res://labs/movement_lab/movement_lab.tscn",
	"Environment": "res://labs/movement_lab/movement_lab_environment.tscn",
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(_timeout)
	for label: String in SCENES:
		await _measure(label, SCENES[label])
	quit(0)


func _measure(label: String, scene_path: String) -> void:
	var load_start := Time.get_ticks_usec()
	var packed := load(scene_path) as PackedScene
	var load_milliseconds := (Time.get_ticks_usec() - load_start) / 1000.0
	var instantiate_start := Time.get_ticks_usec()
	var scene: Node = packed.instantiate()
	var instantiate_milliseconds := (Time.get_ticks_usec() - instantiate_start) / 1000.0
	root.add_child(scene)
	await process_frame
	await process_frame

	var node_count := 0
	var geometry_count := 0
	var csg_count := 0
	var csg_collision_count := 0
	var shadow_light_count := 0
	var material_ids: Dictionary = {}
	for node: Node in scene.find_children("*", "", true, false):
		node_count += 1
		var light := node as Light3D
		if light != null and light.shadow_enabled:
			shadow_light_count += 1
		var geometry := node as GeometryInstance3D
		if geometry == null:
			continue
		geometry_count += 1
		_collect_material_ids(geometry, material_ids)
		var csg := geometry as CSGShape3D
		if csg != null:
			csg_count += 1
			if csg.use_collision:
				csg_collision_count += 1
	var world_environment := scene.find_child("WorldEnvironment", true, false) as WorldEnvironment
	var environment: Environment = world_environment.environment if world_environment != null else null
	print("%s: load %.1f ms | instantiate %.1f ms | nodes %d | geometry %d | CSG %d (%d collisions) | effective materials %d | shadow lights %d | SSAO %s | glow %s | fog %s" % [
		label, load_milliseconds, instantiate_milliseconds, node_count, geometry_count,
		csg_count, csg_collision_count, material_ids.size(), shadow_light_count,
		environment != null and environment.ssao_enabled,
		environment != null and environment.glow_enabled,
		environment != null and environment.fog_enabled])
	scene.free()


func _collect_material_ids(geometry: GeometryInstance3D, material_ids: Dictionary) -> void:
	if geometry.material_override != null:
		material_ids[geometry.material_override.get_instance_id()] = true
		return
	var mesh_instance := geometry as MeshInstance3D
	if mesh_instance != null and mesh_instance.mesh != null:
		for surface: int in range(mesh_instance.mesh.get_surface_count()):
			var material := mesh_instance.mesh.surface_get_material(surface)
			if material != null:
				material_ids[material.get_instance_id()] = true
	var csg_shape := geometry as CSGShape3D
	if csg_shape != null and csg_shape.material != null:
		material_ids[csg_shape.material.get_instance_id()] = true


func _timeout() -> void:
	printerr("FAIL: Environment benchmark timed out")
	quit(1)
