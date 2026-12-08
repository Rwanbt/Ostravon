class_name GunplayDummy
extends Node3D

enum Motion { STATIC, WALK, RUN }
@export var mode: Motion = Motion.STATIC
@export var movement_enabled: bool = true
@export var config: GunplayConfig

@onready var model: Node3D = $Model/Mannequin
@onready var caption: Label3D = $Health
var health: float = 100.0
var _spawn: Vector3
var _spawn_yaw: float
var _progress: float = 0.0
var _dead_time: float = 0.0
var _flash: float = 0.0
var _previous_max: float
var _animation: AnimationPlayer
var _skeleton: Skeleton3D
var _clip: StringName
var _boxes: Array[GunplayHitbox] = []
var _debug_shapes: Array[MeshInstance3D] = []


func _ready() -> void:
	if config == null:
		config = GunplayConfig.new()
	_spawn = position
	_spawn_yaw = rotation.y
	_skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	_animation = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var lower := model.find_child("LowerBody", true, false) as MeshInstance3D
	if lower:
		lower.hide()
	var arms := model.find_child("GunArms", true, false) as MeshInstance3D
	if arms:
		arms.hide()
	_build_boxes()
	_previous_max = config.dummy_health
	health = _previous_max
	_update_caption()


func _physics_process(delta: float) -> void:
	if config.dummy_health != _previous_max:
		if health > 0.0:
			health = minf(config.dummy_health, health * config.dummy_health / _previous_max)
		_previous_max = config.dummy_health
		_update_caption()
	if health <= 0.0:
		_dead_time -= delta
		if _dead_time <= 0.0:
			_respawn()
		return
	_flash = maxf(0.0, _flash - delta)
	caption.modulate = Color(1.0, 0.50, 0.26) if _flash > 0.0 else Color.WHITE
	for shape in _debug_shapes:
		shape.visible = config.show_hitboxes >= 0.5
	_update_track(delta)


func receive_hit(damage: float) -> Dictionary:
	# Collision-layer disabling is deferred: a second impact in the same tick
	# must not kill the mannequin again or restart the respawn timer.
	if health <= 0.0:
		return {"damage": 0.0, "health": health, "killed": false, "target": get_instance_id()}
	var applied := minf(health, maxf(0.0, damage))
	health -= applied
	_flash = 0.18
	_update_caption()
	var killed := health <= 0.0
	if killed:
		_dead_time = config.dummy_respawn
		model.hide()
		for box in _boxes:
			box.set_deferred("collision_layer", 0)
	return {"damage": applied, "health": health, "killed": killed, "target": get_instance_id()}


func _respawn() -> void:
	health = config.dummy_health
	position = _spawn
	rotation.y = _spawn_yaw
	_progress = 0.0
	model.show()
	for box in _boxes:
		box.set_deferred("collision_layer", GunplayHitbox.HIT_LAYER)
	_update_caption()


func _update_track(delta: float) -> void:
	var selected := roundi(config.dummy_mode) - 1 if config.dummy_mode >= 0.5 else mode
	var old := position
	if movement_enabled and selected != Motion.STATIC:
		var radius := config.dummy_path * 0.5
		var sprint := selected == Motion.RUN
		var speed := config.dummy_speed * (1.65 if sprint else 0.72)
		_progress = fposmod(_progress + delta * speed / maxf(radius, 0.2), TAU)
		position = position.move_toward(_spawn + Vector3.BACK * (radius * sin(_progress)), speed * delta)
	var travel := position - old
	var observed_speed := travel.length() / delta
	var clip: StringName = &"Idle"
	if observed_speed > 0.10:
		clip = &"Jog_Fwd" if selected == Motion.RUN else &"Walk"
		var heading := atan2(-travel.x, -travel.z)
		rotation.y = lerp_angle(rotation.y, heading, 1.0 - exp(-10.0 * delta))
	else:
		rotation.y = lerp_angle(rotation.y, _spawn_yaw, 1.0 - exp(-8.0 * delta))
	if _clip != clip:
		_animation.play(clip, 0.13)
		_clip = clip
	var cadence := 5.357 if clip == &"Jog_Fwd" else 0.975
	_animation.speed_scale = 1.0 if clip == &"Idle" else clampf(observed_speed / cadence, 0.15, 2.5)


func _update_caption() -> void:
	caption.text = "%s  %.0f PV" % [name, health]


func _build_boxes() -> void:
	_add_zone(&"head", &"Head", &"", 0.105, 0.24)
	_add_zone(&"torso", &"spine_02", &"neck_01", 0.17, 0.34)
	_add_zone(&"abdomen", &"pelvis", &"spine_02", 0.15, 0.31)
	for side: String in ["l", "r"]:
		_add_zone(&"arm", StringName("upperarm_" + side), StringName("lowerarm_" + side), 0.064, 0.32)
		_add_zone(&"arm", StringName("lowerarm_" + side), StringName("hand_" + side), 0.059, 0.27)
		_add_zone(&"leg", StringName("thigh_" + side), StringName("calf_" + side), 0.085, 0.44)
		_add_zone(&"leg", StringName("calf_" + side), StringName("foot_" + side), 0.071, 0.41)


func _add_zone(zone: StringName, bone: StringName, end: StringName, radius: float, height: float) -> void:
	var origin := _skeleton.find_bone(bone)
	var attachment := BoneAttachment3D.new()
	_skeleton.add_child(attachment)
	attachment.bone_idx = origin
	var direction := _skeleton.get_bone_global_rest(origin).basis.inverse() * Vector3.UP * 0.20
	if not end.is_empty():
		direction = _skeleton.get_bone_global_rest(origin).affine_inverse() 			* _skeleton.get_bone_global_rest(_skeleton.find_bone(end)).origin
	var hitbox := GunplayHitbox.new()
	hitbox.name = String(zone) + "_" + String(bone)
	hitbox.zone = zone
	hitbox.receiver = self
	hitbox.position = direction * (0.36 if zone == &"head" else 0.44)
	hitbox.quaternion = Quaternion(Vector3.UP, direction.normalized())
	attachment.add_child(hitbox)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = maxf(height, radius * 2.0)
	collision.shape = shape
	hitbox.add_child(collision)
	_boxes.append(hitbox)
	var debug := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = shape.height
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.24, 0.20, 0.43) if zone == &"head" else Color(0.10, 0.95, 0.8, 0.24)
	mesh.material = material
	debug.mesh = mesh
	debug.hide()
	hitbox.add_child(debug)
	_debug_shapes.append(debug)
