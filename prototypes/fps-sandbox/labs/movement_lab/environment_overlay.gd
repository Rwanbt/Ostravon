@tool
extends Node

## Applies the shared PBR material library and the daylight setup to an
## instanced Movement Lab. Geometry, collision shapes and gameplay scripts are
## never edited: materials are assigned through material_override, and the
## placeholder WorldEnvironment resource is swapped for a reusable one.

const MATERIAL_CONCRETE: StandardMaterial3D = preload("res://assets/materials/concrete.tres")
const MATERIAL_METAL: StandardMaterial3D = preload("res://assets/materials/metal.tres")
const MATERIAL_METAL_RUSTY: StandardMaterial3D = preload("res://assets/materials/metal_rusty.tres")
const MATERIAL_ASPHALT: StandardMaterial3D = preload("res://assets/materials/asphalt.tres")
const MATERIAL_DIRT: StandardMaterial3D = preload("res://assets/materials/dirt.tres")
const MATERIAL_GRASS: StandardMaterial3D = preload("res://assets/materials/grass.tres")
const MATERIAL_SPAWN_PAD: StandardMaterial3D = preload("res://assets/materials/spawn_pad.tres")

## Keys are the placeholder albedo colours embedded in the Movement Lab scenes.
const MATERIAL_BY_PLACEHOLDER_COLOR: Dictionary = {
	Color(0.18, 0.22, 0.26): MATERIAL_CONCRETE,
	Color(0.22, 0.27, 0.31): MATERIAL_ASPHALT,
	Color(0.51, 0.57, 0.61): MATERIAL_METAL,
	Color(0.4, 0.57, 0.64): MATERIAL_METAL_RUSTY,
	Color(0.53, 0.64, 0.56): MATERIAL_METAL,
	Color(0.63, 0.55, 0.44): MATERIAL_METAL_RUSTY,
	Color(0.33, 0.75, 0.7): MATERIAL_SPAWN_PAD,
	Color(0.2, 0.31, 0.34): MATERIAL_ASPHALT,
	Color(0.46, 0.59, 0.63): MATERIAL_METAL,
	Color(0.25, 0.23, 0.31): MATERIAL_ASPHALT,
	Color(0.66, 0.53, 0.39): MATERIAL_METAL_RUSTY,
	Color(0.39, 0.63, 0.58): MATERIAL_METAL,
}

## Paths are relative to the target instance. They win over colour bindings.
const MATERIAL_BY_TARGET_PATH: Dictionary = {
	"Zones/FreeMovement/ZoneSurface": MATERIAL_GRASS,
	"Zones/Ramps/ZoneSurface": MATERIAL_DIRT,
}

const PLAYER_PATH_PREFIX := "Player"

@export var target: Node3D
@export var environment: Environment = preload("res://assets/environments/daylight_environment.tres")
@export var sun_rotation_degrees := Vector3(-46, -28, 0)
@export var sun_light_color := Color(1.0, 0.93, 0.82)
@export var sun_light_energy := 1.15

var _applied_material_count := 0


func _ready() -> void:
	apply()


func apply() -> void:
	if target == null:
		push_warning("EnvironmentOverlay has no target; nothing applied.")
		return
	_applied_material_count = 0
	_apply_environment()
	_apply_materials()


func get_applied_material_count() -> int:
	return _applied_material_count


func _apply_environment() -> void:
	var world_environment := target.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_environment != null and environment != null:
		world_environment.environment = environment
	var sun := target.get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		return
	sun.rotation_degrees = sun_rotation_degrees
	sun.light_color = sun_light_color
	sun.light_energy = sun_light_energy
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 150.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.5
	sun.shadow_blur = 1.1


func _apply_materials() -> void:
	for node: Node in target.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry == null or _is_inside_player(geometry):
			continue
		var replacement := _replacement_for(geometry)
		if replacement == null:
			continue
		geometry.material_override = replacement
		_applied_material_count += 1


func _is_inside_player(node: Node) -> bool:
	var relative_path := String(target.get_path_to(node))
	return relative_path == PLAYER_PATH_PREFIX or relative_path.begins_with(PLAYER_PATH_PREFIX + "/")


func _replacement_for(node: GeometryInstance3D) -> Material:
	var explicit := MATERIAL_BY_TARGET_PATH.get(String(target.get_path_to(node))) as Material
	if explicit != null:
		return explicit
	var source := _source_material(node) as BaseMaterial3D
	if source == null or source.albedo_texture != null:
		return null
	for placeholder_color: Color in MATERIAL_BY_PLACEHOLDER_COLOR:
		if placeholder_color.is_equal_approx(source.albedo_color):
			return MATERIAL_BY_PLACEHOLDER_COLOR[placeholder_color] as Material
	return null


func _source_material(node: GeometryInstance3D) -> Material:
	if node.material_override != null:
		return node.material_override
	var mesh_instance := node as MeshInstance3D
	if mesh_instance != null and mesh_instance.mesh != null and mesh_instance.mesh.get_surface_count() > 0:
		return mesh_instance.mesh.surface_get_material(0)
	var csg_shape := node as CSGShape3D
	if csg_shape != null:
		return csg_shape.material
	return null
