@tool
extends Node

## E0.2 visual pass: refines the Movement Lab placeholders with the 2K material
## library, swaps in the HDRI environment and exposes Low/Medium/High presets.
## It never edits geometry, collision shapes, the FPS controller, the character
## or the original scene.

const MATERIAL_CONCRETE: StandardMaterial3D = preload("res://assets/environment/materials/concrete_2k.tres")
const MATERIAL_CONCRETE_WALL: StandardMaterial3D = preload("res://assets/environment/materials/concrete_wall.tres")
const MATERIAL_CONCRETE_BARRIER: StandardMaterial3D = preload("res://assets/environment/materials/concrete_barrier.tres")
const MATERIAL_ASPHALT: StandardMaterial3D = preload("res://assets/environment/materials/asphalt_2k.tres")
const MATERIAL_ASPHALT_WORN: StandardMaterial3D = preload("res://assets/environment/materials/asphalt_worn.tres")
const MATERIAL_METAL: StandardMaterial3D = preload("res://assets/environment/materials/metal.tres")
const MATERIAL_METAL_RUSTY: StandardMaterial3D = preload("res://assets/environment/materials/metal_rusty.tres")
const MATERIAL_METAL_PAINTED: StandardMaterial3D = preload("res://assets/environment/materials/metal_painted.tres")
const MATERIAL_DIRT: StandardMaterial3D = preload("res://assets/environment/materials/dirt.tres")
const MATERIAL_GRASS: StandardMaterial3D = preload("res://assets/environment/materials/grass.tres")
const MATERIAL_SPAWN_PAD: StandardMaterial3D = preload("res://assets/environment/materials/spawn_pad_e02.tres")

const FIXTURE_COLOR := Color(0.51, 0.57, 0.61)
const FIXTURE_VARIATIONS: Array[StandardMaterial3D] = [
	MATERIAL_METAL, MATERIAL_METAL, MATERIAL_METAL_RUSTY, MATERIAL_METAL_PAINTED,
]

const MATERIAL_BY_PLACEHOLDER_COLOR: Dictionary = {
	Color(0.18, 0.22, 0.26): MATERIAL_CONCRETE,
	Color(0.22, 0.27, 0.31): MATERIAL_ASPHALT,
	Color(0.4, 0.57, 0.64): MATERIAL_METAL_RUSTY,
	Color(0.53, 0.64, 0.56): MATERIAL_METAL,
	Color(0.63, 0.55, 0.44): MATERIAL_METAL_RUSTY,
	Color(0.33, 0.75, 0.7): MATERIAL_SPAWN_PAD,
	Color(0.2, 0.31, 0.34): MATERIAL_ASPHALT,
	Color(0.46, 0.59, 0.63): MATERIAL_METAL,
	Color(0.25, 0.23, 0.31): MATERIAL_ASPHALT_WORN,
	Color(0.66, 0.53, 0.39): MATERIAL_CONCRETE_BARRIER,
	Color(0.39, 0.63, 0.58): MATERIAL_METAL,
}

const MATERIAL_BY_TARGET_PATH: Dictionary = {
	"Zones/FreeMovement/ZoneSurface": MATERIAL_GRASS,
	"Zones/Ramps/ZoneSurface": MATERIAL_DIRT,
	"Zones/Stairs/ZoneSurface": MATERIAL_CONCRETE_WALL,
	"Zones/JumpPlatforms/ZoneSurface": MATERIAL_ASPHALT_WORN,
	"Zones/Obstacles/ZoneSurface": MATERIAL_ASPHALT_WORN,
	"Zones/NarrowCorridors/ZoneSurface": MATERIAL_CONCRETE_WALL,
	"Zones/Spawn/ZoneSurface": MATERIAL_CONCRETE_WALL,
}

const QUALITY_PRESETS: Array[Dictionary] = [
	{
		"name": "Low",
		"ssao": false,
		"glow": false,
		"shadow_splits": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"shadow_distance": 60.0,
		"msaa": Viewport.MSAA_DISABLED,
		"render_scale": 0.8,
	},
	{
		"name": "Medium",
		"ssao": true,
		"glow": false,
		"shadow_splits": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"shadow_distance": 100.0,
		"msaa": Viewport.MSAA_2X,
		"render_scale": 1.0,
	},
	{
		"name": "High",
		"ssao": true,
		"glow": true,
		"shadow_splits": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"shadow_distance": 150.0,
		"msaa": Viewport.MSAA_4X,
		"render_scale": 1.0,
	},
]

const PLAYER_PATH_PREFIX := "Player"

@export var target: Node3D
@export var environment: Environment = preload("res://assets/environment/environments/industrial_daylight.tres")
@export var sun_rotation_degrees := Vector3(-32, 135, 0)
@export var sun_light_color := Color(1.0, 0.87, 0.72)
@export var sun_light_energy := 4.0
@export var sky_rotation_degrees := Vector3(0, 0, 0)
@export_range(0, 2) var quality_preset := 2

var _world_environment: WorldEnvironment
var _sun: DirectionalLight3D
var _quality_label: Label
var _label_tween: Tween


func _ready() -> void:
	apply()
	_create_quality_label()
	set_quality_preset(quality_preset)


func apply() -> void:
	if target == null:
		push_warning("EnvironmentE02Overlay has no target; nothing applied.")
		return
	_world_environment = target.find_child("WorldEnvironment", true, false) as WorldEnvironment
	_sun = target.find_child("Sun", true, false) as DirectionalLight3D
	if _world_environment != null and environment != null:
		_world_environment.environment = environment
		environment.sky_rotation = sky_rotation_degrees
	if _sun != null:
		_sun.rotation_degrees = sun_rotation_degrees
		_sun.light_color = sun_light_color
		_sun.light_energy = sun_light_energy
	_apply_materials()


func _apply_materials() -> void:
	var variation_index := 0
	for node: Node in target.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry == null or _is_inside_player(geometry):
			continue
		var source := geometry.material_override as BaseMaterial3D
		if source == null or source.albedo_texture != null:
			continue
		var explicit := MATERIAL_BY_TARGET_PATH.get(String(target.get_path_to(geometry))) as Material
		if explicit != null:
			geometry.material_override = explicit
			continue
		var replacement := _replacement_for(source.albedo_color, variation_index)
		if replacement != null:
			geometry.material_override = replacement
			variation_index += 1


func _replacement_for(color: Color, variation_index: int) -> Material:
	if color.is_equal_approx(FIXTURE_COLOR):
		return FIXTURE_VARIATIONS[variation_index % FIXTURE_VARIATIONS.size()]
	for placeholder_color: Color in MATERIAL_BY_PLACEHOLDER_COLOR:
		if placeholder_color.is_equal_approx(color):
			return MATERIAL_BY_PLACEHOLDER_COLOR[placeholder_color] as Material
	return null


func _is_inside_player(node: Node) -> bool:
	var relative_path := String(target.get_path_to(node))
	return relative_path == PLAYER_PATH_PREFIX or relative_path.begins_with(PLAYER_PATH_PREFIX + "/")


func set_quality_preset(index: int) -> void:
	quality_preset = clampi(index, 0, QUALITY_PRESETS.size() - 1)
	var preset: Dictionary = QUALITY_PRESETS[quality_preset]
	if _world_environment != null and _world_environment.environment != null:
		_world_environment.environment.ssao_enabled = preset["ssao"]
		_world_environment.environment.glow_enabled = preset["glow"]
	if _sun != null:
		_sun.directional_shadow_mode = preset["shadow_splits"]
		_sun.directional_shadow_max_distance = preset["shadow_distance"]
	if not Engine.is_editor_hint():
		var viewport := get_viewport()
		viewport.msaa_3d = preset["msaa"]
		viewport.scaling_3d_scale = preset["render_scale"]
	_show_quality_label(preset["name"])


func get_quality_preset_name() -> String:
	return QUALITY_PRESETS[quality_preset]["name"]


func _create_quality_label() -> void:
	if Engine.is_editor_hint() or _quality_label != null:
		return
	var layer := CanvasLayer.new()
	layer.name = "QualityOverlay"
	add_child(layer)
	_quality_label = Label.new()
	_quality_label.name = "QualityLabel"
	_quality_label.position = Vector2(24, 24)
	_quality_label.add_theme_font_size_override("font_size", 20)
	_quality_label.modulate = Color(1, 1, 1, 0)
	layer.add_child(_quality_label)


func _show_quality_label(preset_name: String) -> void:
	if _quality_label == null:
		return
	_quality_label.text = "Quality: %s  (F6 Low / F7 Medium / F8 High)" % preset_name
	_quality_label.modulate = Color(1, 1, 1, 1)
	if _label_tween != null and _label_tween.is_valid():
		_label_tween.kill()
	_label_tween = create_tween()
	_label_tween.tween_interval(2.5)
	_label_tween.tween_property(_quality_label, "modulate:a", 0.0, 0.6)


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_F6:
			set_quality_preset(0)
		KEY_F7:
			set_quality_preset(1)
		KEY_F8:
			set_quality_preset(2)
