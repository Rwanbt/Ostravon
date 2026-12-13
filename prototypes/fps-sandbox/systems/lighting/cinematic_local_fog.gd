extends RefCounted
## Owned world-space fog volumes. Caller must enable volumetric fog on its Environment.

const CONTAINER_NAME := "CinematicLocalFog"
const OWNER_MARKER := &"cinematic_local_fog_owned"
const MAX_VOLUMES := 16
const MAX_DENSITY := 0.012
const MAX_SIZE := 1000.0
const MAX_STRENGTH := 2.0
const DEFAULT_ALBEDO := Color(0.64, 0.70, 0.75)


## Original low-lying haze profiles for a view along -Z. Coordinates are world metres.
static func valley_profiles() -> Array:
	return [
		{"position": Vector3(-12.0, 3.0, -85.0), "size": Vector3(105.0, 9.0, 70.0), "shape": "ellipsoid", "density": 0.0022, "edge_fade": 0.35},
		{"position": Vector3(26.0, 6.0, -180.0), "size": Vector3(150.0, 15.0, 110.0), "shape": "ellipsoid", "density": 0.0018, "edge_fade": 0.40},
		{"position": Vector3(-30.0, 8.0, -275.0), "size": Vector3(190.0, 20.0, 130.0), "shape": "ellipsoid", "density": 0.0016, "edge_fade": 0.45},
	]


## Replace only owned volumes after validating every input. False leaves the old group intact.
## Disabled or non-Forward+ mode clears the owned group without touching global fog.
static func apply(parent: Node3D, profiles: Array, enabled: bool = true, forward_plus: bool = true) -> bool:
	if not is_instance_valid(parent) or parent.is_queued_for_deletion():
		return false
	var previous := parent.get_node_or_null(NodePath(CONTAINER_NAME))
	if previous != null and not _is_owned(previous):
		return false
	if not enabled or not forward_plus or profiles.is_empty():
		clear(parent)
		return true
	if profiles.size() > MAX_VOLUMES:
		return false
	var group := Node3D.new()
	group.name = CONTAINER_NAME
	group.top_level = true
	group.set_meta(OWNER_MARKER, true)
	for entry: Variant in profiles:
		if not entry is Dictionary or not _valid_profile(entry):
			group.free()
			return false
		var volume := _make_volume(entry)
		group.add_child(volume)
	clear(parent)
	parent.add_child(group)
	if group.is_inside_tree():
		group.global_transform = Transform3D.IDENTITY
	return true


## Immediate removal permits deterministic reapply within the same frame.
static func clear(parent: Node3D) -> void:
	if not is_instance_valid(parent):
		return
	var group := parent.get_node_or_null(NodePath(CONTAINER_NAME))
	if group == null or not _is_owned(group):
		return
	parent.remove_child(group)
	group.queue_free()


static func _is_owned(node: Node) -> bool:
	return node is Node3D and node.get_meta(OWNER_MARKER, false) == true


static func _make_volume(profile: Dictionary) -> FogVolume:
	var volume := FogVolume.new()
	volume.position = profile["position"]
	volume.size = profile["size"]
	volume.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX if profile.get("shape", "ellipsoid") == "box" else RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	var material := FogMaterial.new()
	var density := clampf(float(profile.get("density", 0.002)), 0.0, MAX_DENSITY)
	var strength := clampf(float(profile.get("strength", 1.0)), 0.0, MAX_STRENGTH)
	material.density = minf(density * strength, MAX_DENSITY)
	var albedo: Color = profile.get("albedo", DEFAULT_ALBEDO)
	material.albedo = Color(clampf(albedo.r, 0.0, 1.0), clampf(albedo.g, 0.0, 1.0), clampf(albedo.b, 0.0, 1.0))
	material.emission = Color.BLACK
	material.edge_fade = clampf(float(profile.get("edge_fade", 0.35)), 0.0, 1.0)
	material.height_falloff = clampf(float(profile.get("height_falloff", 0.0)), 0.0, 2.0)
	volume.material = material
	return volume


static func _valid_profile(profile: Dictionary) -> bool:
	var position: Variant = profile.get("position")
	var size: Variant = profile.get("size")
	if not position is Vector3 or not position.is_finite() or not size is Vector3 or not size.is_finite():
		return false
	if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0 or size.x > MAX_SIZE or size.y > MAX_SIZE or size.z > MAX_SIZE:
		return false
	var shape: Variant = profile.get("shape", "ellipsoid")
	if not shape is String or shape not in ["box", "ellipsoid"]:
		return false
	var albedo: Variant = profile.get("albedo", DEFAULT_ALBEDO)
	if not albedo is Color or not _finite_color(albedo):
		return false
	for key: String in ["density", "strength", "edge_fade", "height_falloff"]:
		if profile.has(key) and not _finite_number(profile[key]):
			return false
	return true


static func _finite_color(color: Color) -> bool:
	return is_finite(color.r) and is_finite(color.g) and is_finite(color.b) and is_finite(color.a)


static func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
