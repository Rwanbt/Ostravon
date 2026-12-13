extends RefCounted
## Local visual review only. Fixed fixture lights and approximate diffuse
## bounce; no GI, probes, global project settings or physical photometry.
const STATE := &"industrial_art_lighting_state"
const GROUP := &"IndustrialArtLights"
const SUN_KEYS := [&"transform",&"light_color",&"light_energy",&"light_angular_distance",
	&"shadow_enabled",&"shadow_blur"]
const FIXTURE_KEYS := [&"light_color",&"light_energy",&"light_specular",&"omni_range"]


static func _snapshot(node: Object,keys: Array) -> Dictionary:
	var result := {}
	for key: StringName in keys:
		result[key] = node.get(key)
	return result


static func _restore(node: Object,values: Dictionary) -> void:
	if not is_instance_valid(node):
		return
	for key: StringName in values:
		node.set(key,values[key])


static func _world(sun: DirectionalLight3D) -> WorldEnvironment:
	for child: Node in sun.get_parent().get_children():
		if child is WorldEnvironment:
			return child
	return null


## Disable before switching stages or changing to the experimental GI profile.
## Repeated enable on the same stage is idempotent; another stage is rejected.
static func apply(sun: DirectionalLight3D,stage: Node3D,enabled: bool) -> bool:
	if not is_instance_valid(sun):
		return false
	if not enabled:
		if not sun.has_meta(STATE):
			return true
		var saved: Dictionary = sun.get_meta(STATE)
		var world: WorldEnvironment = saved.world.get_ref()
		if is_instance_valid(world):
			world.environment = saved.environment
		_restore(sun,saved.sun)
		for row: Dictionary in saved.fixtures:
			_restore(row.node.get_ref(),row.properties)
		var group: Node3D = saved.group.get_ref()
		if is_instance_valid(group):
			group.free()
		sun.remove_meta(STATE)
		return true
	if not is_instance_valid(stage) or sun.get_parent()==null or stage.get_parent()!=sun.get_parent():
		return false
	if sun.has_meta(STATE):
		var current: Dictionary = sun.get_meta(STATE)
		return current.stage.get_ref()==stage and is_instance_valid(current.group.get_ref())
	var world := _world(sun)
	if world==null or world.environment==null or world.environment.sdfgi_enabled \
			or world.environment.ssr_enabled or stage.has_node(NodePath(GROUP)):
		return false
	# Only the two actual passage luminaires. Never modify arbitrary lights.
	var fixtures: Array[OmniLight3D] = []
	for x: float in [-2.035,2.035]:
		var found: OmniLight3D
		for child: Node in stage.get_children():
			if child is OmniLight3D and child.position.distance_to(Vector3(x,3.45,0))<0.03:
				if found!=null:
					return false
				found=child
		if found==null:
			return false
		fixtures.append(found)
	var env := world.environment.duplicate(false) as Environment
	env.ambient_light_color=Color(0.86,0.89,0.94)
	env.ambient_light_energy=0.66
	env.ssao_intensity=0.55
	env.tonemap_exposure=1.0
	var group := Node3D.new()
	group.name=GROUP
	var fixture_state: Array[Dictionary] = []
	for fixture: OmniLight3D in fixtures:
		fixture_state.append({"node":weakref(fixture),"properties":_snapshot(fixture,FIXTURE_KEYS)})
		# Existing omnidirectional fill becomes subdued spill; the actual
		# fixture gets a downward broad spot with a soft shadow.
		fixture.light_color=Color(0.84,0.90,0.95)
		fixture.light_energy=0.16
		fixture.light_specular=0.15
		fixture.omni_range=3.8
		_spot(group,fixture.position)
	# Broad, low-power diffuse-only stand-ins for sunlit forecourt and
	# concrete floor bounce. No specular fake highlights or shadow maps.
	_bounce(group,"ForecourtBounce",Vector3(-1.6,0.65,3.2),Color(0.98,0.91,0.82),0.38,4.6)
	_bounce(group,"WalkwayBounce",Vector3(1.7,0.55,0.65),Color(0.88,0.91,0.94),0.26,3.8)
	sun.set_meta(STATE,{"stage":weakref(stage),"world":weakref(world),"group":weakref(group),
		"environment":world.environment,"sun":_snapshot(sun,SUN_KEYS),"fixtures":fixture_state})
	world.environment=env
	sun.transform=Transform3D(Basis.from_euler(Vector3(-28,-37,0)*PI/180.0),sun.position)
	sun.light_color=Color(1.0,0.94,0.86)
	sun.light_energy=1.85
	sun.light_angular_distance=2.5
	sun.shadow_enabled=true
	sun.shadow_blur=1.3
	stage.add_child(group)
	return true


static func _spot(parent: Node3D,at: Vector3) -> void:
	var lamp := SpotLight3D.new()
	lamp.name="FixtureDownlight"
	lamp.position=at
	lamp.rotation_degrees.x=-90.0
	lamp.light_color=Color(0.88,0.94,0.98)
	lamp.light_energy=1.15
	lamp.light_specular=0.35
	lamp.spot_range=5.0
	lamp.spot_angle=58.0
	lamp.spot_angle_attenuation=0.55
	lamp.shadow_enabled=true
	lamp.shadow_blur=1.5
	lamp.shadow_bias=0.04
	lamp.shadow_normal_bias=0.08
	parent.add_child(lamp,true)


static func _bounce(parent: Node3D,label: String,at: Vector3,tint: Color,energy: float,radius: float) -> void:
	var fill := OmniLight3D.new()
	fill.name=label
	fill.position=at
	fill.light_color=tint
	fill.light_energy=energy
	fill.light_specular=0.0
	fill.omni_range=radius
	fill.shadow_enabled=false
	parent.add_child(fill)
