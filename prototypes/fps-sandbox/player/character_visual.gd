class_name CharacterVisual
extends Node3D
## Presentation only. Move this node with the owning actor and supply its observed motion.

enum Motion { GROUND, CROUCH, AIR, SLIDE, PRONE, VAULT, MANTLE, PRONE_TRANSITION, SWIM }

signal foot_contact(foot: int, clip: StringName)
enum View { FULL, HIDDEN, LOWER_BODY }
enum JumpStyle { STANDARD, NINJA }

const IDLE: StringName = &"Idle"
const WALK: StringName = &"Walk"
const JOG: StringName = &"Jog_Fwd"
const SPRINT: StringName = &"Sprint"
const CROUCH_IDLE: StringName = &"Crouch_Idle"
const CROUCH_MOVE: StringName = &"Crouch_Fwd"
const TAKEOFF: StringName = &"Jump_Takeoff_Trim"
const VAULT: StringName = &"Move_-_vault"
const AIRBORNE: StringName = &"Jump"
const FALL: StringName = &"Jump_Fall_Derived"
const LAND: StringName = &"Jump_Land"
const LAND_SOFT: StringName = &"Land_Soft_Derived"
const SLIDE_START: StringName = &"Slide_Start"
const SLIDE_LOOP: StringName = &"Slide"
const SLIDE_EXIT: StringName = &"Slide_Exit"
const PRONE_IDLE: StringName = &"Crawl_Idle"
const CRAWL: StringName = &"Crawl_Fwd"
const PRONE_ENTER: StringName = &"Crawl_Enter"
const PRONE_EXIT: StringName = &"Crawl_Exit"
const MANTLE: StringName = &"ClimbUp_1m"
const MANTLE_HIGH: StringName = &"Move_-_climb_up_2_m"
const NINJA_START: StringName = &"NinjaJump_Start"
const NINJA_AIR: StringName = &"NinjaJump_Idle"
const NINJA_FALL: StringName = &"NinjaJump_Fall_Derived"
const NINJA_LAND: StringName = &"NinjaJump_Land"

const PHASE_DRIVEN: Array[StringName] = [PRONE_ENTER, PRONE_EXIT, VAULT, MANTLE, MANTLE_HIGH,
	SLIDE_EXIT, TAKEOFF, NINJA_START, FALL, NINJA_FALL, LAND, LAND_SOFT, NINJA_LAND]
# Two authored heel-strike markers per cycle, measured on the imported rig.
# Foot 0 = left, foot 1 = right. Phases use the same playhead as the skeleton.
const FOOT_CONTACTS := {
	WALK: Vector2(0.0, 0.50), JOG: Vector2(0.02, 0.52),
	SPRINT: Vector2(0.02, 0.53), CROUCH_MOVE: Vector2(0.0, 0.50),
}
const HIGH_MANTLE_THRESHOLD: float = 1.55

const CLIPS: Array[StringName] = [IDLE, WALK, JOG, SPRINT, CROUCH_IDLE, CROUCH_MOVE,
	TAKEOFF, AIRBORNE, FALL, LAND, LAND_SOFT, SLIDE_START, SLIDE_LOOP, SLIDE_EXIT,
	PRONE_IDLE, CRAWL, PRONE_ENTER, PRONE_EXIT, VAULT, MANTLE, MANTLE_HIGH,
	NINJA_START, NINJA_AIR, NINJA_FALL, NINJA_LAND]
const CYCLIC: Array[StringName] = [IDLE, WALK, JOG, SPRINT, CROUCH_IDLE, CROUCH_MOVE,
	AIRBORNE, SLIDE_LOOP, PRONE_IDLE, CRAWL, NINJA_AIR]
const HARD_LANDING_SPEED: float = 6.0
const FALL_THRESHOLD: float = -0.75
const CRAWL_CADENCE: float = 0.80
const TAKEOFF_WINDOW: float = 0.14
const WALK_CADENCE: float = 0.975
const JOG_CADENCE: float = 5.357
const SPRINT_CADENCE: float = 8.25
const SPRINT_CLIP_MIN_SPEED: float = 5.4
const CROUCH_CADENCE: float = 0.75
const IDLE_THRESHOLD: float = 0.16
const CROSSFADE_SECONDS: float = 0.12
const FADE_MINIMUM: float = 0.04
const FADE_MAXIMUM: float = 0.30
const DEFAULT_FADE_KIND: StringName = &"default"

## Share of the adjustable fade ceiling each transition kind gets. AnimationNodeTransition
## applies one fade to every input it leaves, so the incoming clip's share is the
## transition's own duration. Fades are fixed when the request is made, which keeps them
## identical in local play and on a replica fed the same states.
const FADE_KINDS: Dictionary = {
	&"launch": 0.70,
	&"landing": 1.00,
	&"mantle": 1.00,
	&"posture": 0.85,
	&"cycle": 0.85,
	DEFAULT_FADE_KIND: 0.85,
}
const LAUNCH_CLIPS: Array[StringName] = [TAKEOFF, NINJA_START]
const LANDING_CLIPS: Array[StringName] = [LAND, LAND_SOFT, NINJA_LAND]
const POSTURE_CLIPS: Array[StringName] = [PRONE_ENTER, PRONE_EXIT, CROUCH_IDLE, CROUCH_MOVE,
	PRONE_IDLE, CRAWL]
const SLIDE_EXIT_CLIPS: Array[StringName] = [SLIDE_EXIT]

@export var model_scene: PackedScene
@export_range(0.35, 1.8) var crawl_cadence_multiplier: float = 1.0
@export_range(-0.06, 0.12) var prone_visual_offset: float = 0.0
@export_range(0.04, 0.30) var animation_fade: float = CROSSFADE_SECONDS
@export_range(0.14, 0.55) var slide_exit_time: float = 0.28
@export_range(0.0, 1.0) var prone_phase_smoothing: float = 0.45
@export_range(0.7, 1.4) var jump_phase_sync: float = 1.0
@export_range(0.7, 1.4) var landing_phase_sync: float = 1.0
@export_range(0.0, 1.0) var mantle_phase_smoothing: float = 0.40
var animation_debug: float = 0.0

@onready var _tree: AnimationTree = $AnimationTree
@onready var _body: Node3D = $Body
@onready var _model_facing: Node3D = $Body/ModelFacing

var _animation_player: AnimationPlayer
var _skeleton: Skeleton3D
var _hands: Array[MantleHandPlacement] = []
var _selector: AnimationNodeTransition
var _full_mesh: MeshInstance3D
var _lower_mesh: MeshInstance3D
var _fps_torso: MeshInstance3D
var jump_style: JumpStyle = JumpStyle.STANDARD

var _view: View = View.FULL
var _motion: Motion = Motion.GROUND
var _age: float = 0.0
var _ground_transition: StringName = &""
var _last_vertical: float = 0.0
var _clip: StringName = &""
var _rate: float = 1.0
var _ready_to_animate := false
var _clip_time: float = 0.0
var _fade_kind: StringName = DEFAULT_FADE_KIND
var _phase: float = 0.0
var _last_phase_sample: float = 0.0
var _righting_slide := false
var _residual_offset: float = 0.0
var _weapon_facing := false
var _swim_pose: LabSwimPose
var _swim_tilt := 0.0


func _ready() -> void:
	if model_scene == null:
		push_error("CharacterVisual has no model scene.")
		return
	var model := model_scene.instantiate() as Node3D
	_model_facing.add_child(model)
	var arms := model.find_child("GunArms", true, false) as MeshInstance3D
	if arms:
		arms.hide()
	_animation_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skeleton = _find_skeleton(model)
	_full_mesh = model.find_child("Mannequin", true, false) as MeshInstance3D
	_lower_mesh = model.find_child("LowerBody", true, false) as MeshInstance3D
	_fps_torso = model.find_child("FpsChest", true, false) as MeshInstance3D
	if _animation_player == null or _skeleton == null or _full_mesh == null or _lower_mesh == null:
		push_error("The character model lacks the configured skin, meshes or animation player.")
		return
	for index in 2:
		var hand := MantleHandPlacement.new()
		hand.hand_index = index
		_skeleton.add_child(hand)
		_hands.append(hand)
	_swim_pose = LabSwimPose.new()
	_swim_pose.name = "SwimStroke"
	_skeleton.add_child(_swim_pose)
	_swim_pose.active = false
	if _fps_torso:
		_fps_torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ready_to_animate = _build_tree()
	_update_visibility()
	if _ready_to_animate:
		_request_clip(IDLE, 1.0)
		_tree.advance(0.0)


func _update_fps_torso() -> void:
	if _fps_torso == null:
		return
	var camera := get_viewport().get_camera_3d()
	var steep := smoothstep(0.52, 0.96, camera.global_basis.z.y) if camera != null else 0.0
	# Keep the torso behind the sight line when looking almost straight down.
	_model_facing.position.z = 0.19 * steep if _lower_mesh.visible else 0.0
	var bone := _skeleton.find_bone(&"spine_03")
	if bone < 0:
		_fps_torso.hide()
		return
	var chest := _skeleton.to_global(_skeleton.get_bone_global_pose(bone).origin)
	_fps_torso.visible = _lower_mesh.visible and (camera == null
		or camera.global_position.distance_squared_to(chest) > 0.040)


func _build_tree() -> bool:
	var graph := AnimationNodeBlendTree.new()
	var selector := AnimationNodeTransition.new()
	selector.input_count = CLIPS.size()
	_selector = selector
	selector.xfade_time = CROSSFADE_SECONDS
	graph.add_node(&"Selector", selector)
	for index in CLIPS.size():
		var clip := CLIPS[index]
		if not _animation_player.has_animation(clip):
			push_error("Missing visual animation: %s" % clip)
			return false
		var animation := AnimationNodeAnimation.new()
		animation.animation = clip
		_animation_player.get_animation(clip).loop_mode = (
			Animation.LOOP_LINEAR if clip in CYCLIC else Animation.LOOP_NONE)
		selector.set_input_name(index, str(clip))
		graph.add_node(clip, animation)
		var rate_node := StringName("Rate_" + str(clip))
		graph.add_node(rate_node, AnimationNodeTimeScale.new())
		if clip in PHASE_DRIVEN:
			var seek_node := StringName("Seek_" + str(clip))
			graph.add_node(seek_node, AnimationNodeTimeSeek.new())
			graph.connect_node(seek_node, 0, clip)
			graph.connect_node(rate_node, 0, seek_node)
		else:
			graph.connect_node(rate_node, 0, clip)
		graph.connect_node(&"Selector", index, rate_node)
	graph.connect_node(&"output", 0, &"Selector")
	_tree.tree_root = graph
	_tree.anim_player = _tree.get_path_to(_animation_player)
	_tree.root_node = _tree.get_path_to(_animation_player.get_node(_animation_player.root_node))
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true
	return true


func set_view(view: View) -> void:
	_view = view
	if _ready_to_animate:
		_update_visibility()


func get_requested_clip() -> StringName:
	return _clip


func get_playback_rate() -> float:
	return _rate


func get_animation_phase() -> float:
	return _phase


func get_vertical_correction() -> float:
	return _model_facing.position.y


func present(motion: Motion, local_velocity: Vector3, sprinting: bool,
		action_duration: float, delta: float, pose_phase: float = -1.0,
		prone_rising: bool = false, mantle_height: float = 0.0) -> void:
	if not _ready_to_animate:
		return
	_age += delta
	# The landing transition has to read the speed of the descent, and the first
	# frame back on the floor only reports the residual motion: keep the fastest
	# descent and reset it once airborne again.
	_remember_descent(local_velocity.y, motion)
	if motion != _motion:
		_change_motion(motion)
	var planar := Vector2(local_velocity.x, local_velocity.z)
	var speed := planar.length()
	_update_sprint_recovery(speed, sprinting)
	var clip := _select_clip(speed, local_velocity.y, sprinting, prone_rising, mantle_height)
	var target_rate := _clip_rate(clip, speed, action_duration)
	var changed := clip != _clip
	var rate := target_rate if changed else lerpf(_rate, target_rate, 1.0 - exp(-13.0 * delta))
	_request_clip(clip, rate)
	_update_facing(planar, delta)
	_update_visual_offset(pose_phase, prone_rising, delta)
	_update_playhead(clip, pose_phase, delta, changed)


## Remembers how fast the body was falling, so the touchdown can choose between a
## soft and a hard landing whichever node runs first on that tick.
func _remember_descent(vertical: float, motion: Motion) -> void:
	if motion == Motion.AIR:
		_last_vertical = minf(_last_vertical, vertical)
	elif motion != Motion.GROUND and motion != Motion.CROUCH:
		# Sliding or vaulting: no descent to carry into a landing.
		_last_vertical = 0.0


func _change_motion(motion: Motion) -> void:
	var grounded := motion == Motion.GROUND or motion == Motion.CROUCH
	var keep_exit := grounded and _ground_transition == SLIDE_EXIT and _age < slide_exit_time
	if not keep_exit:
		_age = 0.0
		_ground_transition = &""
		if grounded and _motion == Motion.SLIDE:
			_ground_transition = SLIDE_EXIT
			_righting_slide = motion == Motion.GROUND
		elif grounded and _motion == Motion.AIR and _last_vertical < -1.5:
			if jump_style == JumpStyle.NINJA:
				_ground_transition = NINJA_LAND
			else:
				_ground_transition = LAND if _last_vertical <= -HARD_LANDING_SPEED else LAND_SOFT
	_motion = motion
	if keep_exit and motion == Motion.GROUND:
		_righting_slide = true
	_update_visibility()


func _update_visual_offset(pose_phase: float, rising: bool, delta: float) -> void:
	var weight := 0.0
	if _motion == Motion.PRONE:
		weight = 1.0
	elif _motion == Motion.PRONE_TRANSITION and pose_phase >= 0.0:
		weight = smoothstep(0.35, 1.0, 1.0 - pose_phase if rising else pose_phase)
	_residual_offset = lerpf(_residual_offset, weight * prone_visual_offset,
		1.0 - exp(-18.0 * delta))
	var blend_clearance := 0.0
	if _motion == Motion.PRONE_TRANSITION and not rising:
		# Mixing standing and kneeling in local bone space briefly lowers the planted limbs.
		var blend := clampf(_age / animation_fade, 0.0, 1.0)
		blend_clearance = 0.070 * smoothstep(0.0, 0.54, blend) * (1.0 - smoothstep(0.60, 1.0, blend))
	_model_facing.position.y = _residual_offset + blend_clearance


func _update_playhead(clip: StringName, pose_phase: float, delta: float, changed: bool) -> void:
	var duration := _animation_player.get_animation(clip).length
	var previous_phase := _phase
	_clip_time = 0.0 if changed else _clip_time + delta
	var phase := _phase_for_clip(clip, pose_phase, delta, changed)
	if phase < 0.0:
		_phase = _rate * delta / duration + (0.0 if changed else _phase)
		_phase = fposmod(_phase, 1.0) if clip in CYCLIC else minf(_phase, 1.0)
	else:
		_phase = clampf(phase, 0.0, 1.0)
	var drawable := _full_mesh.visible or _lower_mesh.visible
	# The gait tree advances even in head-hidden first person so the same actual
	# animation playhead drives the contact event and the visible skeleton.
	var track_contacts := FOOT_CONTACTS.has(clip) and (drawable or foot_contact.has_connections())
	if drawable or track_contacts:
		if phase >= 0.0:
			_tree.set("parameters/Seek_%s/seek_request" % clip, duration * _phase)
		_tree.advance(delta)
		if drawable:
			_update_fps_torso()
	if track_contacts:
		_phase = fposmod(float(_tree.get("parameters/%s/current_position" % clip)) / duration, 1.0)
		if not changed:
			var contacts: Vector2 = FOOT_CONTACTS[clip]
			for foot in 2:
				if crossed_contact(previous_phase, _phase, contacts[foot]):
					foot_contact.emit(foot, clip)


static func crossed_contact(previous: float, current: float, marker: float) -> bool:
	if is_equal_approx(previous, current):
		return false
	if current < previous:
		return marker > previous or marker <= current
	return marker > previous and marker <= current


func set_swim_pose(enabled: bool, local_velocity: Vector3, delta: float,
		pitch: float = -PI * 0.5, yaw: float = 0.0, center_height: float = 0.25,
		reset_tilt: bool = false) -> void:
	if _swim_pose == null:
		return
	var moving := Vector2(local_velocity.x, local_velocity.z).length() > 0.15
	if enabled:
		_swim_tilt = pitch
		_body.rotation.y = yaw
	else:
		_swim_tilt = 0.0 if reset_tilt else lerpf(_swim_tilt, 0.0, 1.0 - exp(-14.0 * delta))
	_body.rotation.x = _swim_tilt
	var weight := clampf(absf(_swim_tilt) / (PI * 0.5), 0.0, 1.0)
	if weight > 0.001:
		# Position the mesh around the actual capsule centre. Tilt follows the
		# collision envelope exactly; limbs are presentation only.
		var center := Vector3.UP * lerpf(0.9, center_height, weight)
		var rotated_center := Basis(Vector3.UP, _body.rotation.y) * Basis(Vector3.RIGHT, _swim_tilt) * Vector3.UP * 0.9
		_body.position += center - rotated_center
	_swim_pose.active = enabled
	_swim_pose.stroke_speed = 1.15 if moving else 0.45
	_swim_pose.stroke_strength = 1.0 if moving else 0.35


func _phase_for_clip(clip: StringName, phase: float, delta: float, changed: bool) -> float:
	match clip:
		PRONE_ENTER, PRONE_EXIT:
			if phase >= 0.0:
				var eased := lerpf(phase, smoothstep(0.0, 1.0, phase), prone_phase_smoothing)
				return lerpf(0.05, 0.80, eased) if clip == PRONE_ENTER else lerpf(0.10, 0.87, eased)
		MANTLE, MANTLE_HIGH:
			if phase >= 0.0:
				# Filter phase changes around the lip without introducing end-of-climb lag.
				var influence := mantle_phase_smoothing * smoothstep(0.05, 0.23, phase) \
					* (1.0 - smoothstep(0.65, 0.98, phase))
				var filtered := phase if changed else lerpf(_last_phase_sample, phase, 1.0 - exp(-23.0 * delta))
				_last_phase_sample = lerpf(phase, filtered, influence)
				return _last_phase_sample
		VAULT: return phase
		SLIDE_EXIT:
			var progress := clampf(_age / slide_exit_time, 0.0, 1.0)
			var limit := 0.94 if _righting_slide else 0.68
			var desired := smoothstep(0.0, 1.0, progress) * limit
			return desired if changed else move_toward(_phase, desired, delta * 6.0)
		TAKEOFF, NINJA_START:
			return smoothstep(0.0, TAKEOFF_WINDOW / jump_phase_sync, _clip_time) * 0.92
		FALL, NINJA_FALL: return smoothstep(0.0, 0.34 / jump_phase_sync, _clip_time)
		LAND, LAND_SOFT: return _clip_time / _recovery_time()
		NINJA_LAND: return lerpf(0.17, 1.0, _clip_time / _recovery_time())
	return -1.0


func place_mantle_hands(contact: Transform3D, weight: float) -> void:
	if _hands.is_empty():
		return
	var visible_weight := weight if _view == View.FULL else 0.0
	if visible_weight > 0.0:
		var forward := global_basis.inverse() * -contact.basis.z
		_body.rotation.y = atan2(-forward.x, -forward.z)
		# A brief visual lean brings reachable wrists to the lip without moving the actor.
		var ledge_above_feet := contact.origin.y - global_position.y
		var lean := smoothstep(0.20, 0.65, ledge_above_feet) * smoothstep(0.0, 0.55, visible_weight)
		_body.position = forward * (0.10 * lean)
	else:
		_body.position = Vector3.ZERO
	for hand in _hands:
		hand.update_ledge(contact, visible_weight)


func _update_sprint_recovery(speed: float, sprinting: bool) -> void:
	if _ground_transition == &"" or _motion != Motion.GROUND or not sprinting \
			or speed < SPRINT_CLIP_MIN_SPEED:
		return
	var duration := _recovery_time()
	# Overlap the tail instead of waiting for recovery and then fading. A wide
	# fade must still leave at least half the recovery window for the impact pose.
	var overlap := minf(_fade_duration(_fade_kind_for(SPRINT)), duration * 0.5)
	if _age >= duration - overlap:
		_ground_transition = &""


func _select_clip(speed: float, vertical: float, sprinting: bool,
		prone_rising: bool, mantle_height: float) -> StringName:
	if _ground_transition != &"" and _age < _recovery_time():
		return _ground_transition
	match _motion:
		Motion.SWIM: return IDLE
		Motion.CROUCH: return CROUCH_MOVE if speed >= IDLE_THRESHOLD else CROUCH_IDLE
		Motion.AIR:
			if jump_style == JumpStyle.NINJA:
				if vertical < FALL_THRESHOLD:
					return NINJA_FALL
				return NINJA_START if vertical > 0.8 and _age < TAKEOFF_WINDOW / jump_phase_sync else NINJA_AIR
			if vertical < FALL_THRESHOLD:
				return FALL
			return TAKEOFF if vertical > 0.8 and _age < TAKEOFF_WINDOW / jump_phase_sync else AIRBORNE
		Motion.SLIDE: return SLIDE_START if _age < 0.16 else SLIDE_LOOP
		Motion.PRONE: return CRAWL if speed >= IDLE_THRESHOLD else PRONE_IDLE
		Motion.PRONE_TRANSITION: return PRONE_EXIT if prone_rising else PRONE_ENTER
		Motion.VAULT: return VAULT
		Motion.MANTLE: return MANTLE_HIGH if mantle_height >= HIGH_MANTLE_THRESHOLD else MANTLE
	if speed < IDLE_THRESHOLD:
		return IDLE
	if sprinting and speed >= SPRINT_CLIP_MIN_SPEED:
		return SPRINT
	if speed >= 2.45:
		return JOG
	return WALK


func _recovery_time() -> float:
	if _ground_transition == SLIDE_EXIT:
		return slide_exit_time
	return (0.34 if _ground_transition == LAND else 0.24) / landing_phase_sync


func _clip_rate(clip: StringName, speed: float, action_duration: float) -> float:
	match clip:
		WALK: return clampf(speed / WALK_CADENCE, 0.2, 2.5)
		JOG: return clampf(speed / JOG_CADENCE, 0.4, 1.6)
		SPRINT: return clampf(speed / SPRINT_CADENCE, 0.4, 1.6)
		CROUCH_MOVE: return clampf(speed / CROUCH_CADENCE, 0.2, 2.5)
		CRAWL: return clampf(speed / CRAWL_CADENCE * crawl_cadence_multiplier, 0.15, 2.8)
		VAULT, MANTLE, MANTLE_HIGH:
			return _animation_player.get_animation(clip).length / maxf(action_duration, 0.15)
		LAND, LAND_SOFT, NINJA_LAND, SLIDE_EXIT:
			return _animation_player.get_animation(clip).length / _recovery_time()
		TAKEOFF, NINJA_START:
			return _animation_player.get_animation(clip).length / TAKEOFF_WINDOW * jump_phase_sync
		FALL, NINJA_FALL: return _animation_player.get_animation(clip).length / 0.36 * jump_phase_sync
		SLIDE_START: return 4.0
	return 1.0


func _request_clip(clip: StringName, rate: float) -> void:
	if clip != _clip:
		# Every transition goes through the same rule: the F1 ceiling scales the
		# kind's share. A launch used to bypass the setting entirely.
		_fade_kind = _fade_kind_for(clip)
		_selector.xfade_time = _fade_duration(_fade_kind)
		_tree.set("parameters/Selector/transition_request", str(clip))
		_clip = clip
	_tree.set("parameters/Rate_%s/scale" % clip, rate)
	_rate = rate


func _fade_duration(kind: StringName) -> float:
	return clampf(animation_fade * float(FADE_KINDS[kind]),
		FADE_MINIMUM, FADE_MAXIMUM)


## @return the transition kind that sets how long the selector takes to reach this clip.
func _fade_kind_for(clip: StringName) -> StringName:
	if clip in LAUNCH_CLIPS:
		# The impulse must read as instant, so it gets the shortest share.
		return &"launch"
	if clip in LANDING_CLIPS:
		return &"landing"
	if clip == MANTLE or clip == MANTLE_HIGH:
		return &"mantle"
	if clip in SLIDE_EXIT_CLIPS:
		# Standing back up after a slide is a recovery, not a posture change.
		return &"launch"
	if clip in POSTURE_CLIPS and _clip not in POSTURE_CLIPS:
		return &"posture"
	if clip in CYCLIC and _clip in CYCLIC:
		return &"cycle"
	return DEFAULT_FADE_KIND


func set_weapon_facing(enabled: bool) -> void:
	_weapon_facing = enabled


func _update_facing(motion: Vector2, delta: float) -> void:
	# The authored forward cycles are reused by facing the observed travel vector.
	# The local body-only view keeps its orientation aligned with the camera.
	var heading := 0.0
	if not _weapon_facing and _view != View.LOWER_BODY and motion.length() >= IDLE_THRESHOLD \
			and _motion in [Motion.GROUND, Motion.CROUCH, Motion.PRONE, Motion.SLIDE]:
		heading = atan2(-motion.x, -motion.y)
	_body.rotation.y = lerp_angle(_body.rotation.y, heading, 1.0 - exp(-13.0 * delta))


func _update_visibility() -> void:
	_full_mesh.visible = _view == View.FULL
	# These prototype poses can bring the skinned mesh into the near plane.
	_lower_mesh.visible = _view == View.LOWER_BODY and _motion in [Motion.GROUND, Motion.CROUCH, Motion.AIR]
	_update_fps_torso()


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root
	for child in root.get_children():
		var skeleton := _find_skeleton(child)
		if skeleton != null:
			return skeleton
	return null
