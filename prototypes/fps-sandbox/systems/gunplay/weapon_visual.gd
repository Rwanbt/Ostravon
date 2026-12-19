class_name GunplayWeaponVisual
extends Node

const ARMS_MODEL := preload("res://assets/characters/quaternius/mannequin-preview.glb")
const VIEWMODEL := preload("res://systems/gunplay/pistol_viewmodel.tscn")
const HIP := Vector3(0.164, -0.175, -0.32)
const SHOT_POSE_TIME: float = 0.21
## Close-range swing, in seconds. Long enough to read on screen, short enough to
## stay usable at the melee cooldown.
const MELEE_POSE_TIME: float = 0.32
var _displayed_slot: GunplayWeapon.Slot
## Remaining switch time, split at `_swap_raise`: the outgoing weapon's holster
## time lowers it, then the incoming weapon's draw time raises it.
var _swap_time := 0.0
var _swap_lower := 0.0
var _swap_raise := 0.0
# Camera-space direction and reach at each silhouette, independent of firearm sway.
const STRIKE_KEYS: Array[Vector4] = [
	Vector4(-0.55, -0.75, -1.0, 0.32),
	Vector4(-0.64, 0.20, -1.0, 0.38),
	Vector4(0.30, 0.22, -1.0, 0.90),
	Vector4(0.27, 0.21, -1.0, 0.82),
	Vector4(-0.34, 0.03, -1.0, 0.43),
	Vector4(-0.55, -0.75, -1.0, 0.32),
]
const STRIKE_BEATS: Array[float] = [0.0, 0.23, 0.39, 0.47, 0.72, 1.0]
## The fist is at the target between these beats; gameplay harvests there.
const STRIKE_CONTACT_BEAT: float = 0.39

var observer := false

var _weapon: GunplayWeapon
var _camera: FpsCameraEffects
var _third_camera: Camera3D
var _boom: SpringArm3D
var _presentation: FpsPresentation
var _world_skeleton: Skeleton3D
var _world_wrist: int
var _first: Node3D
var _third: Node3D
var _clips: Array[AnimationPlayer] = []
var _pose := GunplayUpperBodyPose.new()
var _pose_ready := false
var _humanoid_animation: AnimationPlayer
var _aim: float = 0.0
var _lower: float = 0.0
var _prone_view: float = 0.0
var _stow: float = 0.0
## 0 when the weapon is out of the hands, 1 when it is ready. Timed by the
## weapon's own holster and draw durations, so the hand visibly keeps up with the
## weight it carries.
var _equip_weight: float = 0.0
var _upper_weight: float = 0.0
var _recoil := Vector2.ZERO
var _recoil_travel: float = 0.0
var _camera_kick := Vector2.ZERO
var _sway := Vector2.ZERO
var _previous_view_axis := Vector3.ZERO
var _fire_time: float = 0.0
var _melee_time: float = 0.0
## Set once per strike so the contact beat is emitted exactly once.
var _melee_contact_sent := true
var _world_punch: GunplaySupportHandPose
const StrikeBodyPose := preload("res://systems/gunplay/strike_body_pose.gd")
var _strike_body: StrikeBodyPose
var _world_weapon_hand: GunplaySupportHandPose
var _reload_phase: float = 0.0
var _feedback: GunplayFeedback
var _step: float = 0.0
var _arms: Node3D
var _arms_skeleton: Skeleton3D
var _arms_animation: AnimationPlayer
var _arms_clip: StringName
var _grip_bone: int
var _right_grip: Marker3D
var _left_grip: Marker3D
var _rear: Marker3D
var _front: Marker3D
var _world_grip: Marker3D
var _world_support: Marker3D
var _world_muzzle: Marker3D
var _low_pose := GunplayLowPose.new()
var _support: GunplaySupportHandPose
var _primary_pose: GunplayPrimaryHandPose
var _look_pose: GunplayLookPose
var _third_wrist: GunplayPrimaryHandPose
var _character_visual: CharacterVisual
var _debug_points: Array[MeshInstance3D] = []
## World firing axis (eye -> camera centre point, see aim_ray_direction()) the
## drawn shoulder weapon and torso follow, and how much of the aim pose is
## blended in. The barrel itself is then placed from the drawn muzzle towards
## aim_point(), so the third-person eye/muzzle parallax cannot leave it off its
## own tracer.
var _third_aim := Vector3.FORWARD
var _third_aim_weight: float = 0.0


func _ready() -> void:
	_setup.call_deferred()


func _setup() -> void:
	if not is_inside_tree():
		return
	_weapon = get_parent() as GunplayWeapon
	var player := _weapon.player
	_camera = player.first_person_camera as FpsCameraEffects
	_boom = player.get_node("ViewPivot/ThirdPersonRig") as SpringArm3D
	_third_camera = _boom.get_node("Camera") as Camera3D
	_presentation = player.get_node("Presentation") as FpsPresentation
	# Presentation owns the mount transforms, so the weapon can only learn the
	# drawn barrel from here; the runtime keeps the logical muzzle as fallback.
	_weapon.set_muzzle_provider(_visible_muzzle)
	var visual := player.get_node("CharacterVisual") as CharacterVisual
	_character_visual = visual
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	_humanoid_animation = visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_pose_ready = _pose.setup(visual)
	if skeleton != null:
		_world_skeleton = skeleton
		_world_wrist = skeleton.find_bone(&"hand_r")
		_look_pose = GunplayLookPose.new()
		_look_pose.influence = 0.0
		skeleton.add_child(_look_pose)
		_low_pose.setup(skeleton)
		_world_weapon_hand = GunplaySupportHandPose.new()
		_world_weapon_hand.side = &"r"
		skeleton.add_child(_world_weapon_hand)
		_strike_body = StrikeBodyPose.new()
		skeleton.add_child(_strike_body)
		_world_punch = GunplaySupportHandPose.new()
		skeleton.add_child(_world_punch)
		# Last modifier: the eye, both grips, the strike and the weapon hand have
		# already posed the arm, so the trigger wrist is the one that settles the
		# grip on the drawn gun. Influence owns the blend, so it can hand the
		# wrist back to the low poses and to the authored clip.
		_third_wrist = GunplayPrimaryHandPose.new()
		_third_wrist.name = "ThirdPrimaryWrist"
		_third_wrist.influence = 0.0
		skeleton.add_child(_third_wrist)
		skeleton.skeleton_updated.connect(_align_third_grip)
	_feedback = GunplayFeedback.new()
	_feedback.name = "Feedback"
	add_child(_feedback)
	if observer:
		_feedback.attach_observed_source(player)
	_rebuild_mounts(_weapon.current_slot)
	_weapon.weapon_changed.connect(_on_weapon_changed)
	_weapon.fired.connect(_on_fire)
	_weapon.projectile_impact.connect(_on_projectile_impact)
	_weapon.reloading.connect(_on_reload)
	_weapon.equipment_changed.connect(_on_equip)
	player.respawned.connect(_reset_feedback)


func _on_weapon_changed(slot: GunplayWeapon.Slot) -> void:
	if not _weapon.equipped:
		_rebuild_mounts(slot)
		return
	# A switch that lands while the outgoing weapon is still on its way down keeps
	# the running dip: the mount changes to the most recent slot at the bottom, so
	# a quick double press never snaps the weapon back up mid-motion.
	if _swap_time > _swap_raise:
		return
	# The mount changes at the bottom of the dip, so the switch reads as one
	# motion: the old weapon goes down for its own holster time, the new one comes
	# up for its own draw time.
	_swap_lower = _weapon.config_for(_displayed_slot).holster_time
	_swap_raise = _weapon.config_for(slot).draw_time
	_swap_time = _swap_lower + _swap_raise


func _advance_swap(delta: float) -> void:
	_swap_time = maxf(0.0, _swap_time - delta)
	if _swap_time <= _swap_raise and _displayed_slot != _weapon.current_slot:
		_rebuild_mounts(_weapon.current_slot)


func _swap_dip() -> float:
	if _swap_time <= 0.0:
		return 0.0
	if _swap_time > _swap_raise:
		return 1.0 - smoothstep(_swap_raise, _swap_raise + _swap_lower, _swap_time)
	return smoothstep(0.0, _swap_raise, _swap_time)


## Linear in wall-clock time, not smoothed: a duration the weapon owns is the
## whole point of the setting, and an exponential would make every weapon settle
## at the same visible speed.
func _update_equip_weight(delta: float) -> void:
	var target := float(_weapon.equipped)
	var duration := _weapon.config.draw_time if _weapon.equipped else _weapon.config.holster_time
	_equip_weight = move_toward(_equip_weight, target, delta / maxf(duration, 0.01))


func _rebuild_mounts(slot: GunplayWeapon.Slot) -> void:
	_displayed_slot = slot
	var old_first := _first
	var old_third := _third
	_feedback.retire_muzzles()
	_clips.clear()
	_debug_points.clear()
	_first = _make_mount(_camera)
	_right_grip = _first.get_node("PrimaryGrip") as Marker3D
	_left_grip = _first.get_node("SupportGrip") as Marker3D
	_rear = _first.get_node("RearSight") as Marker3D
	_front = _first.get_node("FrontSight") as Marker3D
	if _arms != null:
		_arms.reparent(_first, false)
	elif not observer:
		_setup_first_person_arms()
	_feedback.add_muzzle(_first, (_first.get_node("Muzzle") as Marker3D).position)
	if _world_skeleton != null:
		_third = _make_mount(_weapon.player)
		_world_grip = _third.get_node("PrimaryGrip") as Marker3D
		_world_support = _third.get_node("SupportGrip") as Marker3D
		_world_muzzle = _third.get_node("Muzzle") as Marker3D
		_feedback.add_muzzle(_third, (_third.get_node("Muzzle") as Marker3D).position)
	_reset_feedback()
	for mount: Node3D in [old_first, old_third]:
		if is_instance_valid(mount):
			mount.hide()
			mount.queue_free()


func aim_blend() -> float:
	return _aim


## @return world position of the Muzzle marker of the mount that is actually
## drawn, or null when no weapon is visible this frame (holstered, scope
## overlay, observer without a mount). Called by GunplayWeapon per shot.
func _visible_muzzle() -> Variant:
	var third := _presentation != null \
		and _presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON
	var mount: Node3D = _third if third else _first
	if not is_instance_valid(mount) or not mount.visible:
		return null
	var marker := mount.get_node_or_null("Muzzle") as Marker3D
	return marker.global_position if marker != null else null


func _make_mount(parent: Node3D) -> Node3D:
	var scene := _weapon.config.viewmodel if _weapon.config.viewmodel != null else VIEWMODEL
	var mount := scene.instantiate() as Node3D
	parent.add_child(mount)
	var animation := mount.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation:
		_clips.append(animation)
	var colors: Array[Color] = [Color.ORANGE, Color.CYAN, Color.YELLOW, Color.TOMATO, Color.LIME_GREEN]
	var markers := ["RearSight", "FrontSight", "Muzzle", "PrimaryGrip", "SupportGrip"]
	for index in markers.size():
		var marker := mount.get_node(markers[index]) as Marker3D
		var point := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.004
		mesh.height = 0.008
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = colors[index]
		mesh.material = material
		point.mesh = mesh
		point.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(point)
		point.hide()
		_debug_points.append(point)
	mount.hide()
	return mount


func _process(delta: float) -> void:
	if not is_instance_valid(_first):
		return
	_advance_swap(delta)
	var cfg := _weapon.config_for(_displayed_slot)
	var usable := _weapon.can_act()
	var third := _presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON
	_aim = _weapon.handling.aim_fraction
	var motion := _posture_weights()
	_lower = lerpf(_lower, motion.x, 1.0 - exp(-14.0 * delta))
	var prone := _weapon.handling.stance == GunplayHandling.Stance.PRONE
	_prone_view = lerpf(_prone_view, float(prone), 1.0 - exp(-14.0 * delta))
	_stow = lerpf(_stow, motion.y, 1.0 - exp(-26.0 * delta))
	_update_equip_weight(delta)
	# The shoulder reticle is always live, so the drawn weapon follows the exact
	# firing axis whenever the body can hold it. aim_ray_direction() is the
	# pre-spread direction the next shot takes, shoulder convergence included;
	# aim_direction() is the first-person look axis, about SHOULDER_PITCH above
	# the reticle.
	_third_aim = _weapon.aim_ray_direction() if third else _weapon.aim_direction()
	var holding := is_instance_valid(_third) and _weapon.equipped and third \
		and not _weapon.player.swimming and not _weapon.player.floating_prone \
		and _stow < 0.92 and usable and _weapon.reload_remaining <= 0.0
	_third_aim_weight = lerpf(_third_aim_weight, float(holding), 1.0 - exp(-12.0 * delta))
	_fire_time = maxf(0.0, _fire_time - delta)
	_melee_time = maxf(0.0, _melee_time - delta)
	if not _melee_contact_sent and _melee_time <= MELEE_POSE_TIME * (1.0 - STRIKE_CONTACT_BEAT):
		_melee_contact_sent = true
		_weapon.strike_contact.emit()
	_update_recoil(delta, cfg)
	_update_reload()
	_presentation.set_armed_body(_weapon.equipped)
	# Stays drawn until the lowering motion reaches the bottom, so a holster order
	# is something the player sees instead of a model that vanishes.
	var drawn := _equip_weight > 0.0
	var water := _weapon.player.swimming or _weapon.player.floating_prone
	var reloading := _weapon.reload_remaining > 0.0
	_first.visible = (not water or reloading) and not observer and not third \
		and (_melee_time > 0.0 or (drawn and _stow < 0.92 and (cfg.scope_zoom <= 1.0 or _aim < 0.52)))
	for child in _first.get_children():
		if child is Node3D and child != _arms and not child is Marker3D:
			child.visible = drawn
	_update_viewmodel(delta, cfg)
	_update_cameras(delta, cfg, third)
	_update_third(delta, third)
	_update_poses(delta, usable)
	for point in _debug_points:
		point.visible = cfg.viewmodel_debug >= 0.5
	_feedback.advance(delta, cfg.effects_intensity)


func _posture_weights() -> Vector2:
	if _weapon.player.swimming or _weapon.player.floating_prone:
		return Vector2(0.35, 0.0) if _weapon.reload_remaining > 0.0 else Vector2.ONE
	# X lowers the weapon; Y withdraws the camera rig for tight body poses.
	match _weapon.handling.stance:
		GunplayHandling.Stance.SPRINT: return Vector2(0.48, 0.0)
		GunplayHandling.Stance.CROUCH: return Vector2(0.12, 0.0)
		GunplayHandling.Stance.AIR: return Vector2(0.36, 0.0)
		GunplayHandling.Stance.SLIDE: return Vector2(0.45, 0.0)
		GunplayHandling.Stance.PRONE: return Vector2(0.03, 0.0)
		GunplayHandling.Stance.HANDS_BUSY:
			if _weapon.player.is_dodge_rolling() and _weapon.reload_remaining > 0.0:
				return Vector2(0.45, 0.0)
			return Vector2.ONE
	return Vector2.ZERO


func _update_recoil(delta: float, cfg: GunplayConfig) -> void:
	_recoil *= exp(-cfg.recoil_return * delta)
	_recoil_travel *= exp(-cfg.recoil_return * 1.16 * delta)
	_camera_kick *= exp(-cfg.recoil_return * 0.78 * delta)


func _update_viewmodel(delta: float, cfg: GunplayConfig) -> void:
	var pivot := _camera.get_parent() as Node3D
	var look_axis := -pivot.global_basis.z
	if _previous_view_axis.is_zero_approx():
		_previous_view_axis = look_axis
	var look_change := _camera.global_basis.inverse() * (look_axis - _previous_view_axis)
	_previous_view_axis = look_axis
	var mouse_sway := Vector2(-look_change.x, -look_change.y).limit_length(0.08) / 0.08
	_sway = _sway.lerp(mouse_sway, 1.0 - exp(-13.0 * delta))
	var speed := _weapon.player.horizontal_speed
	_step = fposmod(_step + delta * speed * 2.45, TAU)
	var stride := Vector2(sin(_step), cos(_step * 2.0) * 0.55) * clampf(speed / 5.0, 0.0, 1.0)
	var modifiers := _weapon.handling.modifiers
	var unstable := clampf(1.0 - modifiers.w, 0.0, 0.7)
	var movement := (_sway * 0.72 + stride) * cfg.weapon_sway * modifiers.z * lerpf(1.0, unstable * 0.23, _aim)
	# The shoulder swap belongs to the eye: mirror the whole first-person
	# presentation across the camera axis so the weapon and both arms cross with
	# it. ADS stays centred because _ads_transform owns that pose.
	var side := _presentation.get_shoulder_blend()
	var hip_base := Vector3(0.17, -0.205, -0.27) if _weapon.current_slot == GunplayWeapon.Slot.SMG else HIP
	var hip := hip_base.lerp(Vector3(0.132, -0.079, -0.34), _prone_view)
	hip.x = hip.x * side + cfg.weapon_horizontal_offset * side
	hip.y += cfg.weapon_vertical_offset
	hip.z += cfg.weapon_depth_offset
	var low_ready := _lower * (1.0 - _aim)
	var tuck := -0.17 * low_ready - 0.25 * _stow - 0.095 * (1.0 - _equip_weight)
	var reload_lift := sin(PI * _reload_phase) * 0.095 if _weapon.reload_remaining > 0.0 else 0.0
	var hip_angles := Vector3(cfg.weapon_pitch_offset,
		cfg.weapon_yaw_offset * side, cfg.weapon_roll_offset * side) * PI / 180.0
	var hip_transform := Transform3D(Basis.from_euler(hip_angles), hip)
	var pose := hip_transform.interpolate_with(_ads_transform(cfg.ads_eye_distance), _aim)
	var kick := Vector3(deg_to_rad(_recoil.x) - 0.48 * low_ready - 0.38 * reload_lift,
		deg_to_rad(_recoil.y), movement.x * 0.75 * side)
	pose.basis = Basis.from_euler(kick) * pose.basis
	pose.origin += Vector3(movement.x * side, movement.y + tuck + reload_lift,
		_recoil_travel - reload_lift * 0.22)
	var strike_weight := _punch_weight()
	pose.basis *= Basis.from_euler(Vector3(-0.22, -0.10, 0.12) * strike_weight)
	pose.origin += Vector3(0.055, -0.09, 0.025) * strike_weight
	var swap := maxf(_swap_dip(), 1.0 - _equip_weight)
	pose.basis *= Basis(Vector3.RIGHT, -0.85 * swap)
	pose.origin += Vector3(0.10 * side, -0.34, 0.06) * swap
	_first.transform = pose


func _ads_transform(distance: float) -> Transform3D:
	var direction := _weapon.aim_direction()
	var axis := _camera.global_basis.inverse() * direction
	var anchor := axis * distance
	var sight_axis := _rear.position.direction_to(_front.position)
	var rotation := Basis.looking_at(axis) * Basis.looking_at(sight_axis).inverse()
	return Transform3D(rotation, anchor - rotation * _rear.position)


func _update_cameras(delta: float, cfg: GunplayConfig, third: bool) -> void:
	_camera.weapon_zoom = _aim if _weapon.equipped else 0.0
	_camera.weapon_aim_fov = cfg.aim_fov if cfg.scope_zoom <= 1.0 else rad_to_deg(
		2.0 * atan(tan(deg_to_rad(_camera.base_fov) * 0.5) / cfg.scope_zoom))
	_camera.weapon_kick = _camera_kick
	_camera.weapon_aim_recoil = _weapon.aim_recoil if _weapon.equipped else Vector2.ZERO
	if observer:
		return
	_third_camera.fov = lerpf(70.0, cfg.aim_fov, _aim)
	var shoulder := GunplayHitscan.shoulder_offset(_aim, _weapon.handling.stance, third and _weapon.equipped)
	var camera_blend := 1.0 - exp(-12.0 * delta)
	_boom.position = _boom.position.lerp(shoulder, camera_blend)
	_boom.spring_length = GunplayHitscan.shoulder_distance(_aim if third else 0.0)
	_third_camera.rotation_degrees.x = GunplayHitscan.SHOULDER_PITCH + _weapon.aim_recoil.x
	_third_camera.rotation_degrees.y = _weapon.aim_recoil.y


func _update_third(delta: float, third: bool) -> void:
	if not is_instance_valid(_third):
		return
	var water := _weapon.player.swimming or _weapon.player.floating_prone
	_third.visible = (not water or _weapon.reload_remaining > 0.0) and _weapon.equipped and third and _stow < 0.92
	# The torso has to face the camera yaw while the barrel holds the firing
	# axis, or the arms would reach across the chest; a reloading or lowering
	# weapon hands the body back to the travel-facing gait.
	_character_visual.set_weapon_facing(_third.visible and _third_aim_weight > 0.15)
	_look_pose.world_right = _weapon.player.global_basis.x
	var low_ready := _third.visible and _weapon.can_act() and _weapon.reload_remaining <= 0.0
	_low_pose.advance(delta, _weapon.handling.stance, low_ready, -_camera.global_basis.z,
		_weapon.player.global_position.y, _world_grip.transform, _world_support.position)
	var low := _low_pose.weight
	_look_pose.influence = _third_aim_weight * (1.0 - low) if _third.visible else 0.0
	# Lean the torso onto the same axis as the barrel, so the authored aim clip
	# and the drawn gun pitch together instead of the clip staying level.
	_look_pose.pitch = asin(clampf(_third_aim.y, -1.0, 1.0))
	if _third_wrist != null:
		# The grip's own frame, exactly as the first-person arms use it: the
		# trigger hand keeps the gun's yaw and pitch instead of the clip's.
		_third_wrist.target_basis = _world_grip.global_transform.basis
		_third_wrist.influence = _third_aim_weight * (1.0 - low) if _third.visible else 0.0
	var dip := maxf(_swap_dip(), _punch_weight() * 0.55)
	var basis := _weapon.player.global_basis
	_world_weapon_hand.punch(basis * Vector3(0.35, -1.0, -0.25),
		_weapon.player.global_position + basis * Vector3(0.70, 1.0, 0.15),
		0.76, dip if _third.visible else 0.0)


func _align_third_grip() -> void:
	if not is_inside_tree() or not _third.is_visible_in_tree() or not _world_skeleton.is_inside_tree():
		return
	var wrist := _world_skeleton.global_transform * _world_skeleton.get_bone_global_pose(_world_wrist)
	var held := wrist.orthonormalized() * _world_grip.transform.affine_inverse()
	var up := _weapon.player.global_basis.y
	var look := _third_aim
	if is_instance_valid(_world_muzzle):
		var target := _weapon.aim_point()
		var muzzle := _world_muzzle.global_position
		# The barrel is drawn from the muzzle that actually fires, along the ray
		# that reaches the target point; merely keeping it parallel to the eye
		# axis leaves the shoulder eye/muzzle parallax visible on the crosshair.
		if target.is_finite() and muzzle.distance_to(target) > 0.05:
			look = muzzle.direction_to(target)
	var oriented := Basis.looking_at(look, up)
	var low := _low_pose.weight
	var basis := held.basis.slerp(oriented, _third_aim_weight).slerp(_low_pose.basis, low)
	_third.global_transform = Transform3D(basis, wrist.origin - basis * _world_grip.position)


func _update_poses(delta: float, usable: bool) -> void:
	if not _pose_ready:
		return
	var desired_weight := float(is_instance_valid(_third) and _third.visible and (usable or _weapon.reload_remaining > 0.0))
	_upper_weight = lerpf(_upper_weight, desired_weight, 1.0 - exp(-12.0 * delta))
	# Shoulder view always shows a live reticle, so the body holds the authored
	# aim clip there even at hip; only the range frame uses the idle clip.
	var aiming_pose := _aim > 0.5 or _third_aim_weight > 0.5
	var clip: StringName = &"Pistol_Aim_Neutral" if aiming_pose else &"Pistol_Idle"
	var rate := 1.0
	var phase := -1.0
	if _weapon.reload_remaining > 0.0:
		clip = &"Pistol_Reload"
		rate = _pose_clip_length(clip) / _weapon.reload_duration
		phase = _reload_phase
	elif _fire_time > 0.0:
		clip = &"Pistol_Shoot"
		rate = _pose_clip_length(clip) / SHOT_POSE_TIME
		phase = 1.0 - _fire_time / SHOT_POSE_TIME
	var action_time := _pose_clip_length(clip) * phase
	var weight := _upper_weight
	# Preserve the roll tuck and the supporting arm while prone; the weapon
	# and the reload timeline remain visible, without overriding the whole pose.
	if clip == &"Pistol_Reload" and (_weapon.player.is_dodge_rolling() or _weapon.handling.stance == GunplayHandling.Stance.PRONE):
		weight *= 0.35
	_pose.update(weight, clip, rate, action_time, _low_pose.weight)
	if _world_punch != null:
		var key := _sample_strike_pose(1.0 - _melee_time / MELEE_POSE_TIME)
		var basis := _camera.global_basis
		_strike_body.pose_basis = _weapon.player.global_basis
		var strike_weight := _punch_weight()
		_strike_body.accent = Vector3(0.13 * key.x, -0.43 * key.x, -0.15 * key.x) * strike_weight
		var planted := _weapon.player.is_on_floor() and _weapon.player.horizontal_speed < 0.25
		_strike_body.support_shift = Vector3(0.08 * key.x, -0.06, -0.06 * key.x) * strike_weight if planted else Vector3.ZERO
		var shoulder := _world_skeleton.to_global(_world_skeleton.get_bone_global_pose(
			_world_punch.get_root_bone(0)).origin)
		_world_punch.punch(basis * Vector3(key.x, key.y, key.z),
			shoulder + basis * Vector3(-0.65, -0.40 - 0.23 * key.x, 0.05),
			key.w, _punch_weight())
	if _first.visible:
		_update_first_person_arms(clip, rate, action_time, delta)


func _update_reload() -> void:
	if _weapon.reload_remaining <= 0.0:
		if _reload_phase > 0.0:
			_feedback.cancel_reload()
			for animation in _clips:
				if animation.current_animation == _weapon.config.reload_clip:
					animation.stop()
		_reload_phase = 0.0
		return
	_reload_phase = _weapon.reload_progress()


func _setup_first_person_arms() -> void:
	_arms = ARMS_MODEL.instantiate() as Node3D
	_first.add_child(_arms)
	_arms.rotation.y = PI
	for child in _arms.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		mesh.visible = mesh.name == &"GunArms"
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arms_skeleton = _arms.find_child("Skeleton3D", true, false) as Skeleton3D
	_arms_animation = _arms.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_grip_bone = _arms_skeleton.find_bone(&"hand_r")
	_primary_pose = GunplayPrimaryHandPose.new()
	_primary_pose.name = "PrimaryHandPose"
	_arms_skeleton.add_child(_primary_pose)
	_support = GunplaySupportHandPose.new()
	_support.name = "SupportHandIK"
	_arms_skeleton.add_child(_support)
	_arms_skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_arms_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func _update_first_person_arms(clip: StringName, rate: float, time: float, delta: float) -> void:
	# A bare-hand strike has no firearm clip; the support-hand IK owns the whole
	# punch, so the authored arms clip is left alone.
	if clip.is_empty():
		return
	if _arms_clip != clip:
		_arms_animation.play(clip, 0.09)
		_arms_clip = clip
	_arms_animation.speed_scale = rate
	if time >= 0.0 and absf(_arms_animation.current_animation_position - time) > 0.075:
		_arms_animation.seek(maxf(0.0, time - rate * delta))
	_arms_animation.advance(delta)
	var wrist := _arms_skeleton.global_transform * _arms_skeleton.get_bone_global_pose(_grip_bone)
	var wrist_in_rig := _arms.global_transform.affine_inverse() * wrist
	var cfg := _weapon.config
	var primary := _right_grip.global_transform
	primary.origin += _first.global_basis * Vector3(
		cfg.arms_horizontal_offset, cfg.arms_vertical_offset, cfg.arms_depth_offset)
	var rig_basis := Basis(Vector3.UP, PI)
	_arms.transform = Transform3D(rig_basis, _first.to_local(primary.origin) - rig_basis * wrist_in_rig.origin)
	_primary_pose.target_basis = primary.basis
	var support := _left_grip.to_global(Vector3(cfg.support_horizontal_offset,
		cfg.support_vertical_offset, cfg.support_depth_offset))
	var usable := _weapon.reload_remaining <= 0.0 and _stow < 0.08
	var support_weight := (1.0 - _lower * 0.55) * 0.96 if usable else 0.0
	var grip_pole := _first.to_global(Vector3(-0.26, -0.22, 0.13))
	if _melee_time > 0.0:
		_update_first_person_strike(support, grip_pole, support_weight if _weapon.equipped else 0.0)
	else:
		_support.track(support, grip_pole, support_weight)
	_arms_skeleton.advance(delta)


func _update_first_person_strike(grip: Vector3, grip_pole: Vector3, grip_weight: float) -> void:
	var phase := 1.0 - _melee_time / MELEE_POSE_TIME
	var key := _sample_strike_pose(phase)
	var direction := Vector3(key.x, key.y, key.z)
	var pole := _camera.to_global(Vector3(-0.65, -0.40 - 0.23 * key.x, 0.05))
	var weight := _punch_weight()
	_shape_strike_arm(weight)
	var target := _support.punch_target(_camera.global_basis * direction, key.w)
	_support.track(grip.lerp(target, weight) if grip_weight > 0.0 else target,
		grip_pole.lerp(pole, weight), lerpf(grip_weight, 1.0, weight))


func _shape_strike_arm(weight: float) -> void:
	var shoulder := _arms_skeleton.find_bone(&"upperarm_l")
	var parent := _arms_skeleton.get_bone_parent(shoulder)
	var parent_basis := _arms_skeleton.global_basis * _arms_skeleton.get_bone_global_pose(parent).basis
	var lift := parent_basis.inverse() * (_camera.global_basis * Vector3(-0.07, 0.15, -0.07))
	_arms_skeleton.set_bone_pose_position(shoulder,
		_arms_skeleton.get_bone_rest(shoulder).origin + lift * weight)
	for finger: String in ["index", "middle", "ring", "pinky", "thumb"]:
		for joint in range(1, 4):
			var bone := _arms_skeleton.find_bone(StringName("%s_0%d_l" % [finger, joint]))
			if bone < 0:
				continue
			var rest := _arms_skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			var curl := rest * Quaternion(Vector3.BACK, -1.25)
			_arms_skeleton.set_bone_pose_rotation(bone,
				_arms_skeleton.get_bone_pose_rotation(bone).slerp(curl, weight))


func _sample_strike_pose(phase: float) -> Vector4:
	for index in range(1, STRIKE_BEATS.size()):
		if phase <= STRIKE_BEATS[index]:
			return STRIKE_KEYS[index - 1].lerp(STRIKE_KEYS[index],
				smoothstep(STRIKE_BEATS[index - 1], STRIKE_BEATS[index], phase))
	return STRIKE_KEYS.back()


func _pose_clip_length(clip: StringName) -> float:
	var animation := _humanoid_animation.get_animation(clip)
	return animation.length if animation != null else SHOT_POSE_TIME


func _finish_swap() -> void:
	_swap_time = 0.0
	if _displayed_slot != _weapon.current_slot:
		_rebuild_mounts(_weapon.current_slot)


func _on_fire(result: Dictionary) -> void:
	_finish_swap()
	# A strike is not a shot: no ammunition pose, no recoil, no gunshot cue.
	if bool(result.get("melee", false)):
		_melee_time = MELEE_POSE_TIME
		_melee_contact_sent = false
		_feedback.melee(bool(result.has("damage")), _weapon.config.sound_intensity)
		return
	var cfg := _weapon.config
	var side := 1.0 if _weapon.shots % 2 == 0 else -1.0
	var impulse := Vector2(cfg.recoil_vertical, cfg.recoil_horizontal * side) * _weapon.handling.modifiers.y
	_recoil = (_recoil + impulse * lerpf(1.0, 0.72, _aim)).limit_length(11.5)
	_recoil_travel = minf(0.064, _recoil_travel + impulse.x * 0.012)
	_camera_kick = (_camera_kick + impulse * cfg.recoil_camera * lerpf(0.85, 0.75, _aim)).limit_length(6.0)
	_fire_time = SHOT_POSE_TIME
	_play(_weapon.config.fire_clip, minf(SHOT_POSE_TIME, 1.0 / cfg.fire_rate))
	var feedback_event := result.duplicate()
	if observer:
		feedback_event.erase("damage")
	# Presentation-only origin, without adding data to the network protocol.
	var origin := _weapon.player.global_position + Vector3.UP * 1.4
	if not observer:
		origin = _camera.global_position - _camera.global_basis.z * 0.35
	feedback_event["acoustic_origin"] = result.get("tracer_origin", origin)
	_feedback.shot(feedback_event, cfg.effects_intensity, cfg.sound_intensity, _weapon.shots)


func _on_projectile_impact(result: Dictionary) -> void:
	_feedback.impact(result, float(result.get("visual_gain", 1.0)),
		float(result.get("audio_gain", 1.0)))


func _punch_weight() -> float:
	var phase := 1.0 - _melee_time / MELEE_POSE_TIME
	return smoothstep(0.0, 0.15, phase) * (1.0 - smoothstep(0.62, 1.0, phase))


func _punch_extension() -> float:
	var phase := 1.0 - _melee_time / MELEE_POSE_TIME
	var drive := smoothstep(0.16, 0.40, phase) * (1.0 - smoothstep(0.48, 0.86, phase))
	return lerpf(0.32, 0.91, drive)


func _on_reload(duration: float) -> void:
	_finish_swap()
	_reload_phase = 0.0
	_play(_weapon.config.reload_clip, duration)
	_feedback.reload_cue(_weapon.config.sound_intensity, duration, _weapon.current_slot)


func _on_equip(value: bool) -> void:
	_presentation.set_armed_body(value)
	if value:
		if not _weapon.config.equip_clip.is_empty():
			# Stretch the racking clip over the draw so the hands and the motion
			# finish together instead of the clip ending mid-raise.
			_play(_weapon.config.equip_clip, _weapon.config.draw_time)
		_feedback.handling_cue(_weapon.config.sound_intensity)
	else:
		_reset_feedback()


func _reset_feedback() -> void:
	_recoil = Vector2.ZERO
	_recoil_travel = 0.0
	_camera_kick = Vector2.ZERO
	_sway = Vector2.ZERO
	_previous_view_axis = Vector3.ZERO
	_aim = 0.0
	_prone_view = 0.0
	_fire_time = 0.0
	_melee_time = 0.0
	_melee_contact_sent = true
	_reload_phase = 0.0
	_feedback.reset()
	for animation in _clips:
		animation.stop()


func _play(clip: StringName, duration: float) -> void:
	for animation in _clips:
		if animation.has_animation(clip):
			animation.stop()
			animation.play(clip, 0.02, animation.get_animation(clip).length / duration)
