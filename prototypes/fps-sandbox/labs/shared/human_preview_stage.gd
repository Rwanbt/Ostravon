extends RefCounted
## Reusable viewport construction and camera. Each lab owns its own instance.
## Model stays stationary; orbit only transforms the camera.
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
var container: SubViewportContainer
var viewport: SubViewport
var stage: Node3D
var pivot: Node3D
var model: Node3D
var camera: Camera3D
var target := Vector3(0,0.9,0)
var distance: float = 3.2
var yaw: float = 0.0
var pitch: float = 0.0

func build(column: Control) -> void:
	container = SubViewportContainer.new()
	container.stretch = true
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(container)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_4X
	container.add_child(viewport)
	stage = Node3D.new()
	viewport.add_child(stage)
	pivot = Node3D.new()
	stage.add_child(pivot)
	model = MODEL.instantiate()
	pivot.add_child(model)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#202b35")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#cbd8e8")
	environment.environment.ambient_light_energy = 0.3
	stage.add_child(environment)
	camera = Camera3D.new()
	camera.fov = 43.0
	stage.add_child(camera)
	camera.current = true
	_update_camera()
	_add_light(Vector3(-2,2.5,3),0.9,Color("#fff8ef"))
	_add_light(Vector3(2,1.7,1),0.45,Color("#e3edff"))
	_add_light(Vector3(0,2.4,-2),0.22,Color.WHITE)

func frame(center: Vector3, radius: float, reset_angles: bool = false) -> void:
	target = center
	distance = clampf(radius,0.18,8.0)
	if reset_angles:
		yaw = 0.0
		pitch = 0.0
	_update_camera()

func view(direction: String) -> void:
	match direction:
		"Front": yaw = 0.0; pitch = 0.0
		"Left": yaw = -PI/2; pitch = 0.0
		"Right": yaw = PI/2; pitch = 0.0
		"Back": yaw = PI; pitch = 0.0
		"Top": yaw = 0.0; pitch = deg_to_rad(89.0)
		"Bottom": yaw = 0.0; pitch = deg_to_rad(-89.0)
	_update_camera()

func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			distance = clampf(distance*(0.88 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/0.88),0.18,8.0)
			_update_camera()
			return true
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw = fposmod(yaw-event.relative.x*0.006+PI,TAU)-PI
			pitch = clampf(pitch+event.relative.y*0.006,deg_to_rad(-89),deg_to_rad(89))
			_update_camera()
			return true
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			var metres_per_pixel: float = 2.0*distance*tan(deg_to_rad(camera.fov*0.5))/maxf(container.size.y,1.0)
			target += (-camera.global_basis.x*event.relative.x+camera.global_basis.y*event.relative.y)*metres_per_pixel
			_update_camera()
			return true
	return false

func _update_camera() -> void:
	if not is_instance_valid(camera):
		return
	var offset := Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.position = target+offset
	camera.look_at(target)

func _add_light(position: Vector3, energy: float, color: Color) -> void:
	var light := DirectionalLight3D.new()
	light.position = position
	light.light_energy = energy
	light.light_color = color
	stage.add_child(light)
	light.look_at(Vector3(0,0.9,0))
