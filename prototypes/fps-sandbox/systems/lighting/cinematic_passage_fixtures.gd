extends RefCounted
## Review-only approximation of the two authored 2.65 m strip luminaires.
## Two broad downlights per strip, with a small retained omnidirectional spill.
var _group:Node3D
var _saved:Dictionary={}
func active()->bool: return is_instance_valid(_group)
func start(stage:Node3D,desktop:bool)->bool:
	if active() or not desktop or not is_instance_valid(stage) or not stage.is_inside_tree() or stage.has_node("CinematicPassageFixtures"): return false
	var fixtures:Array[OmniLight3D]=[]
	for x:float in [-2.035,2.035]:
		var match_light:OmniLight3D
		for child in stage.get_children():
			if child is OmniLight3D and child.position.distance_to(Vector3(x,3.45,0))<0.03:
				if match_light!=null: return false
				match_light=child
		if match_light==null: return false
		fixtures.append(match_light)
	_group=Node3D.new()
	_group.name="CinematicPassageFixtures"
	stage.add_child(_group)
	for fixture in fixtures:
		_saved[fixture]=fixture.light_energy
		fixture.light_energy*=0.30
		for z:float in [-0.75,0.75]:
			var spot:=SpotLight3D.new()
			spot.name="StripSegment"
			spot.position=Vector3(fixture.position.x,3.54,z)
			spot.rotation_degrees.x=-90.0
			spot.light_color=fixture.light_color
			spot.light_energy=float(_saved[fixture])*4.0
			spot.light_specular=0.25
			spot.spot_range=5.0
			spot.spot_angle=66.0
			spot.spot_angle_attenuation=0.65
			spot.shadow_enabled=true
			spot.shadow_bias=0.04
			spot.shadow_normal_bias=0.08
			spot.shadow_blur=1.5
			spot.shadow_caster_mask&=~(1<<19)
			_group.add_child(spot,true)
	return true
func restore()->void:
	for fixture in _saved:
		if is_instance_valid(fixture): fixture.light_energy=_saved[fixture]
	_saved.clear()
	if active(): _group.free()
	_group=null
