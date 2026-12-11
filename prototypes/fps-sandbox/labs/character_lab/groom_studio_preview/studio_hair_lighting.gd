extends RefCounted
## Local look-development rig; never changes the shared preview stage defaults.
const PRESETS: Array[String] = ["Référence","Studio doux","Contre-jour","Lumière latérale"]
var _lights: Array[DirectionalLight3D] = []
var _environment: Environment
var _reference: Array[Dictionary] = []
var _ambient: Dictionary = {}
var preset: int = 0

func bind(stage: Node3D) -> bool:
	if not is_instance_valid(stage):
		return false
	var lights: Array[DirectionalLight3D] = []
	var environment: Environment
	for child: Node in stage.get_children():
		if child is DirectionalLight3D:
			lights.append(child)
		elif child is WorldEnvironment:
			environment = child.environment
	if lights.size()!=3 or environment==null:
		return false
	_lights = lights
	_environment = environment
	_reference.clear()
	for light: DirectionalLight3D in _lights:
		_reference.append({"transform":light.transform,"energy":light.light_energy,"color":light.light_color,"shadow":light.shadow_enabled})
	_ambient = {"energy":environment.ambient_light_energy,"color":environment.ambient_light_color}
	preset = 0
	return true

func apply(index: int, shadows: bool = false, intensity: float = 1.0) -> bool:
	if index<0 or index>=PRESETS.size() or not is_finite(intensity) or intensity<0.25 or intensity>2.0 or _reference.size()!=3 or not is_instance_valid(_environment):
		return false
	for light: DirectionalLight3D in _lights:
		if not is_instance_valid(light):
			return false
	# All presets start from reference so changes cannot accumulate.
	for i: int in 3:
		var light: DirectionalLight3D = _lights[i]
		var original: Dictionary = _reference[i]
		light.transform = original.transform
		light.light_energy = original.energy
		light.light_color = original.color
		light.shadow_enabled = original.shadow
	_environment.ambient_light_energy = _ambient.energy
	_environment.ambient_light_color = _ambient.color
	match index:
		1:
			_set_light(0,Vector3(-2,3.2,3),0.90,Color("#fff5e8"))
			_set_light(1,Vector3(2,2.1,2),0.70,Color("#eaf1ff"))
			_set_light(2,Vector3(0,2.8,-2),0.45,Color("#ffffff"))
			_environment.ambient_light_energy = 0.42
		2:
			_set_light(0,Vector3(-2,2.5,3),0.38,Color("#e5efff"))
			_set_light(1,Vector3(2,1.7,1),0.18,Color("#eff4ff"))
			_set_light(2,Vector3(0,2.6,-3),1.65,Color("#ffe0b9"))
			_environment.ambient_light_energy = 0.24
		3:
			_set_light(0,Vector3(-3,2.0,0.5),1.30,Color("#fff1de"))
			_set_light(1,Vector3(2,2,1),0.13,Color("#dce8ff"))
			_set_light(2,Vector3(0,2.4,-2),0.35,Color("#ffffff"))
			_environment.ambient_light_energy = 0.18
	for i: int in 3:
		_lights[i].light_energy *= intensity
		# Only key or backlight casts a shadow; avoid three expensive maps.
		if shadows:
			_lights[i].shadow_enabled = i==(2 if index==2 else 0)
	_environment.ambient_light_energy *= intensity
	preset = index
	return true

func _set_light(index: int, position: Vector3, energy: float, color: Color) -> void:
	var light: DirectionalLight3D = _lights[index]
	light.position = position
	light.look_at(Vector3(0,0.9,0))
	light.light_energy = energy
	light.light_color = color
