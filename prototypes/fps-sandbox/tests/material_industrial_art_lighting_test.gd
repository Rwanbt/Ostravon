extends SceneTree
const Art := preload("res://labs/material_lab/industrial_art_lighting.gd")
const Passage := preload("res://labs/material_lab/realism_industrial_passage.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,label: String) -> void:
	checks += 1
	failures += int(not condition)
	print(("PASS " if condition else "FAIL ")+label)

func _run() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var sun := Passage.lighting(parent)
	var world: WorldEnvironment
	for child: Node in parent.get_children():
		if child is WorldEnvironment:
			world=child
	var stage := Node3D.new()
	parent.add_child(stage)
	var fixtures: Array[OmniLight3D] = []
	for x: float in [-2.035,2.035]:
		var fixture := OmniLight3D.new()
		fixture.position=Vector3(x,3.45,0)
		fixture.light_color=Color(0.82,0.94,1)
		fixture.light_energy=0.4
		fixture.omni_range=5.0
		stage.add_child(fixture)
		fixtures.append(fixture)
	var reference := world.environment
	var original_sun := Art._snapshot(sun,Art.SUN_KEYS)
	var original_fixtures := fixtures.map(func(f:OmniLight3D):return Art._snapshot(f,Art.FIXTURE_KEYS))
	var other := Node3D.new()
	parent.add_child(other)
	_expect(not Art.apply(sun,other,true) and world.environment==reference and Art._snapshot(sun,Art.SUN_KEYS)==original_sun,"Missing fixtures reject atomically")
	_expect(Art.apply(sun,stage,false),"Inactive disable is safe")
	_expect(Art.apply(sun,stage,true),"Art lighting enables")
	var group := stage.get_node_or_null(NodePath(Art.GROUP))
	_expect(group!=null and group.get_child_count()==4,"Four bounded local lights")
	_expect(world.environment!=reference and not world.environment.sdfgi_enabled and not world.environment.ssr_enabled
		and is_equal_approx(reference.ambient_light_energy,0.8),"Independent environment, no GI/SSR or mutation")
	var light_count := 0
	var shadow_count := 0
	var spot_count := 0
	for child: Light3D in group.get_children():
		light_count += 1
		shadow_count += int(child.shadow_enabled)
		if child is SpotLight3D:
			spot_count += 1
			_expect(child.transform.basis.z.dot(Vector3.UP)>0.99 and child.shadow_blur>1.0,"Downward fixture, soft shadow")
		else:
			_expect(child.light_specular==0.0 and not child.shadow_enabled,"Diffuse-only bounce")
	_expect(light_count==4 and shadow_count==2 and spot_count==2,"Bounded shadow cost")
	_expect(Art.apply(sun,stage,true) and group==stage.get_node(NodePath(Art.GROUP)),"Repeat enable is idempotent")
	_expect(not Art.apply(sun,other,true),"Cannot switch stages without restore")
	var art_sun := Art._snapshot(sun,Art.SUN_KEYS)
	_expect(Art.apply(sun,stage,false) and world.environment==reference and not is_instance_valid(group),"Immediate removal and exact environment restore")
	_expect(Art._snapshot(sun,Art.SUN_KEYS)==original_sun,"Exact sun restoration")
	_expect(fixtures.map(func(f:OmniLight3D):return Art._snapshot(f,Art.FIXTURE_KEYS))==original_fixtures,"Exact fixture restoration")
	_expect(Art.apply(sun,stage,true) and Art._snapshot(sun,Art.SUN_KEYS)==art_sun,"Deterministic re-enable")
	_expect(Art.apply(sun,stage,false) and Art.apply(sun,stage,false),"Repeated disable")
	reference.sdfgi_enabled=true
	_expect(not Art.apply(sun,stage,true) and world.environment==reference,"GI profile rejected without mutation")
	reference.sdfgi_enabled=false
	parent.free()
	print("INDUSTRIAL ART LIGHTING "," ",checks-failures," passed, ",failures," failed")
	quit(0 if failures==0 else 1)
