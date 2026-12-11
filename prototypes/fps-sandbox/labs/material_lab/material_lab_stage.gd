class_name MaterialLabStage
extends Node3D
## Two instances in independent worlds provide the same geometry and lighting
## at the same origin; world-space projection cannot shift between A and B.

const SHAPES := ["Sphère", "Plan UV (2 m)", "Bloc", "Module architectural", "Mur UV (20 m)", "Sol UV (2 m)", "Sol UV (20 m)"]
const LIGHTS := ["Soleil direct", "Ciel couvert", "Intérieur", "Industriel", "Faible lumière", "Contre-jour"]
const QUALITY := ["Faible", "Moyen", "Élevé", "Ultra"]

var _environment: Environment
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _fill: OmniLight3D
var _camera: Camera3D
var _sample: Node3D
var _ground: MeshInstance3D
var _surfaces: Array[MeshInstance3D] = []
var _material: Material
var _shape := 0
var _distance := 1.0
var _floor_angle := 55.0


func _ready() -> void:
	_build_environment()
	_build_camera()
	_build_floor()
	_sample = Node3D.new()
	add_child(_sample)
	set_shape(0)
	set_light(0)


func _build_environment() -> void:
	_sky = ProceduralSkyMaterial.new()
	_sky.sky_top_color = Color(0.23, 0.42, 0.68)
	_sky.sky_horizon_color = Color(0.72, 0.77, 0.82)
	_sky.ground_bottom_color = Color(0.13, 0.12, 0.11)
	_sky.ground_horizon_color = Color(0.45, 0.44, 0.42)
	_sky.sun_angle_max = 15.0
	var sky := Sky.new()
	sky.sky_material = _sky
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color(0.76, 0.82, 0.9)
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	add_child(_sun)
	_fill = OmniLight3D.new()
	_fill.position = Vector3(1.7, 2.4, 2.0)
	_fill.omni_range = 9.0
	add_child(_fill)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = 38.0
	add_child(_camera)
	_camera.current = true
	set_distance(1.0)


func _build_floor() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(30, 30)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.23, 0.24, 0.25)
	floor_material.roughness = 0.85
	floor_mesh.material = floor_material
	var floor_node := MeshInstance3D.new()
	_ground = floor_node
	floor_node.mesh = floor_mesh
	floor_node.position.y = -0.02
	add_child(floor_node)


func set_shape(index: int) -> void:
	_shape = clampi(index, 0, SHAPES.size() - 1)
	for mesh: MeshInstance3D in _surfaces:
		_sample.remove_child(mesh)
		mesh.queue_free()
	_surfaces.clear()
	match _shape:
		0:
			var sphere := SphereMesh.new()
			sphere.radius = 0.83
			sphere.height = 1.66
			sphere.radial_segments = 96
			sphere.rings = 48
			_add_mesh(sphere, Vector3(0, 0.88, 0))
		1:
			var plane := QuadMesh.new()
			plane.size = Vector2(2, 2)
			_add_mesh(plane, Vector3(0, 1.05, 0))
		2:
			_add_box(Vector3(1.6, 1.6, 1.6), Vector3(0, 0.8, 0))
		3:
			_add_box(Vector3(1.8, 1.7, 0.18), Vector3(0, 0.85, 0))
			_add_box(Vector3(0.18, 1.7, 0.75), Vector3(-0.81, 0.85, 0.38))
			_add_box(Vector3(1.8, 0.12, 0.85), Vector3(0, 0.06, 0.34))
		4:
			var wall := QuadMesh.new()
			wall.size = Vector2(20, 20)
			_add_mesh(wall, Vector3(0, 10.0, 0))
		5, 6:
			var floor_sample := PlaneMesh.new()
			var extent := 20.0 if _shape == 6 else 2.0
			floor_sample.size = Vector2(extent, extent)
			_add_mesh(floor_sample, Vector3.ZERO)
	set_distance(_distance)


func _add_box(size: Vector3, at: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	_add_mesh(box, at)


func _add_mesh(mesh: Mesh, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = _material
	_sample.add_child(node)
	_surfaces.append(node)


func set_ground_visible(visible: bool) -> void:
	_ground.visible = visible


func set_sample_visible(visible: bool) -> void:
	_sample.visible = visible


func set_material(material: Material) -> void:
	_material = material
	for node: MeshInstance3D in _surfaces:
		node.material_override = material


func set_distance(factor: float) -> void:
	_distance = clampf(factor, 0.65, 3.0)
	var target := Vector3(0, 10.0, 0) if _shape == 4 else Vector3(0, 0.9, 0)
	var offset := Vector3(2.6, 1.6, 4.2)
	if _shape in [1, 4]:
		offset = Vector3(0, 0.15, 4.9) * (10.0 if _shape == 4 else 1.0)
	if _shape in [5, 6]:
		target = Vector3.ZERO
		var elevation := deg_to_rad(_floor_angle)
		var radius := 4.9 * (10.0 if _shape == 6 else 1.0)
		offset = Vector3(0, sin(elevation), cos(elevation)) * radius
	_camera.position = target + offset * _distance
	_camera.look_at(target)



func set_floor_angle(degrees: float) -> void:
	_floor_angle = clampf(degrees, 15.0, 80.0)
	set_distance(_distance)


func set_light(index: int) -> void:
	_sun.rotation_degrees = Vector3(-45, -35, 0)
	_sun.light_color = Color(1.0, 0.94, 0.83)
	_sun.light_energy = 1.4
	_fill.light_color = Color(0.83, 0.9, 1.0)
	_fill.light_energy = 0.0
	_environment.ambient_light_energy = 0.65
	_sky.sky_energy_multiplier = 1.0
	match index:
		1:
			_sun.light_energy = 0.25
			_sun.light_color = Color(0.86, 0.91, 1.0)
			_environment.ambient_light_energy = 0.9
		2:
			_sun.light_energy = 0.0
			_fill.light_energy = 2.2
			_fill.light_color = Color(1.0, 0.83, 0.66)
			_environment.ambient_light_energy = 0.23
			_sky.sky_energy_multiplier = 0.15
		3:
			_sun.light_energy = 0.12
			_fill.light_energy = 3.0
			_fill.light_color = Color(0.75, 0.87, 1.0)
			_environment.ambient_light_energy = 0.22
			_sky.sky_energy_multiplier = 0.2
		4:
			_sun.light_energy = 0.05
			_fill.light_energy = 0.45
			_environment.ambient_light_energy = 0.08
			_sky.sky_energy_multiplier = 0.06
		5:
			_sun.rotation_degrees = Vector3(-30, 145, 0)
			_sun.light_energy = 2.0
			_environment.ambient_light_energy = 0.25


func set_quality(index: int) -> void:
	var viewport := get_viewport()
	viewport.scaling_3d_scale = [0.65, 0.85, 1.0, 1.0][index]
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED,
		Viewport.MSAA_2X, Viewport.MSAA_4X][index]
	_sun.shadow_enabled = index > 0
