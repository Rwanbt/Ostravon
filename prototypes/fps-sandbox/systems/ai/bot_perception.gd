class_name BotPerception
extends RefCounted

var visible := false
var known := false
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var age := INF
var seen_height := 1.15
var seen_point := Vector3.ZERO
var source := &"none"


func advance(delta: float, memory_seconds: float) -> void:
	age += delta
	if age > memory_seconds:
		known = false
		visible = false
		source = &"none"
		velocity = Vector3.ZERO


func sample(observer: FpsController, target: FpsController, profile: BotDifficulty,
		target_alive: bool) -> void:
	visible = false
	if not target_alive or not is_instance_valid(target):
		return
	var eye := observer.first_person_camera.global_position
	var forward := -observer.first_person_camera.global_basis.z
	var target_eye := target.first_person_camera.global_position
	var height := maxf(0.3, target_eye.y - target.global_position.y)
	for fraction: float in [0.72, 1.0, 0.4]:
		var point := target.global_position.lerp(target_eye, fraction)
		if eye.distance_to(point) > profile.vision_distance:
			continue
		if forward.dot(eye.direction_to(point)) < cos(deg_to_rad(profile.vision_angle * 0.5)):
			continue
		if not clear_line(observer, eye, point, target):
			continue
		visible = true
		known = true
		position = target.global_position
		velocity = target.get_real_velocity()
		seen_height = height * fraction
		seen_point = point
		source = &"vision"
		age = 0.0
		return


func hear(observer: FpsController, origin: Vector3, loudness: float,
		profile: BotDifficulty, random: RandomNumberGenerator) -> void:
	if visible or (source == &"vision" and age < 0.35):
		return
	var eye := observer.first_person_camera.global_position
	var radius := loudness * profile.hearing_scale
	if not clear_line(observer, eye, origin):
		radius *= 0.48
	if eye.distance_to(origin) > radius:
		return
	var uncertainty := 0.7 + eye.distance_to(origin) * 0.055
	position = origin + Vector3(random.randf_range(-uncertainty, uncertainty), 0,
		random.randf_range(-uncertainty, uncertainty))
	source = &"sound"
	velocity = Vector3.ZERO
	known = true
	age = 0.0


func share_observation(other: BotPerception) -> void:
	if visible or not other.known or other.source == &"squad" or (known and age <= other.age + 0.15):
		return
	position = other.position
	velocity = Vector3.ZERO
	seen_height = other.seen_height
	known = true
	age = other.age + 0.15
	source = &"squad"


func reset() -> void:
	visible = false
	known = false
	age = INF
	source = &"none"
	velocity = Vector3.ZERO


static func clear_line(observer: FpsController, origin: Vector3, end: Vector3,
		target: FpsController = null) -> bool:
	var exclude: Array[RID] = [observer.get_rid()]
	if is_instance_valid(target):
		exclude.append(target.get_rid())
	var query := PhysicsRayQueryParameters3D.create(origin, end, 1, exclude)
	return observer.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
