class_name CharacterVisual
extends Node3D
## Presentation only. Move this node with the owning actor and supply its observed motion.

enum Motion { GROUND, CROUCH, AIR, SLIDE, PRONE, VAULT, MANTLE, PRONE_TRANSITION, SWIM, ROLL }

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

# Dodge roll presentation. The visual turns a full somersault about the tucked
# body's centre, and the pivot height is measured each frame so the envelope
# rests on the floor. HIPS_HEIGHT is only the fallback: the rig's real pelvis
# height is read at _ready.
const HIPS_HEIGHT: float = 0.9167
const ROLL_TURN: float = TAU
const ROLL_TUCK_IN: float = 0.44
const ROLL_TUCK_OUT: float = 0.48
const ROLL_FINISH_TIME: float = 0.15
const ROLL_SETTLE_RATE: float = 24.0
## The arms keep their tuck through the landing and open a little slower than the
## body, so the hands never reach for the floor while the feet are still folded.
const ROLL_ARM_SETTLE_RATE: float = 14.0
const ROLL_ACTIVE_THRESHOLD: float = 0.01
## Dive extension: a dive reaches along its frozen travel direction before the
## tuck rolls the body into a ball. Progress shares of the roll; the plain low
## roll keeps its original tuck curve exactly. The dive forms and releases its
## ball more slowly than the low roll: the support has to move from the feet to
## the back and then back onto the planted feet, and that hand-over is what a
## short tuck window turned into a single-frame pop.
const ROLL_DIVE_EXTEND_IN: float = 0.20
const ROLL_DIVE_TUCK_START: float = 0.28
const ROLL_DIVE_TUCK_IN: float = 0.28
const ROLL_DIVE_TUCK_OUT: float = 0.30
## The dive lands the roll with a residual tuck instead of unfolding its legs in
## the last frames of the somersault: the support hand-over from the back to the
## planted feet then happens over the settle, while the body is already upright.
const ROLL_DIVE_EXIT_HOLD: float = 0.30
const ROLL_DIVE_SETTLE_RATE: float = 24.0
## A dive's launch arc keeps the actor off the floor for the first ~70% of the
## roll, so no bone can really touch it yet. The pivot eases toward the measured
## ball height at this step instead of following every limb, then lands exactly on
## the measurement once the actor is down. Presentation only: no speed is
## reported to the controller.
const ROLL_DIVE_AIR_END: float = 0.72
const ROLL_DIVE_AIR_PIVOT_STEP: float = 0.07
## A grounded low roll can ease its descent (the body cannot sink through the
## floor while it is being lifted) but never its rise. The entry pivot is eased
## down to the measured ball height instead of snapping to it while the curl is
## still forming; the rise on the way out keeps the feet on the floor.
const ROLL_LOW_DESCENT_STEP: float = 0.08
## The low roll also curls before it tips: the somersault starts after this share
## of the roll, so the tuck is already forming when the body first goes over. The
## endpoints stay 0 and one full turn.
## The low roll keeps the same hand-over staging as the dive so its endpoint is
## still neutral after the settle: a small residual ball at the last rolling frame,
## then the feet recover as the pose clears. The scalar curve still starts and
## ends at 0 over the motion.
const ROLL_LOW_EXIT_HOLD: float = 0.25
## A small dive-like anticipation for the low roll too: the curl leads the tip by
## this share of the roll. Endpoints stay upright at 0 and one full turn at 1.
const ROLL_LOW_TURN_START: float = 0.05
## The arms are the only aim chain that can be near-antipodal to the animated
## pose during a locomotion crossfade, and a shortest-arc blend across that pair
## flips on a single frame. The arm layer is capped per tick; it still reaches its
## target a frame or two later but can never snap in one frame. The legs and the
## torso are not capped: their chain has to stay coherent with the floor envelope.
const ROLL_POSE_MAX_STEP: float = 0.40
const ROLL_POSE_BONES: Array[StringName] = [
	&"upperarm_l", &"lowerarm_l", &"hand_l",
	&"upperarm_r", &"lowerarm_r", &"hand_r",
]
const DODGE_ROLL_POSE := preload("res://player/dodge_roll_pose.gd")
## Surface radius around each envelope bone. The grounded somersault places the
## tucked body on these spheres, so the roll hugs the floor instead of spinning
## in the air when the downward side is the back or the chest. The hands take the
## first contact of a dive, so the arms belong to the envelope too.
const ROLL_ENVELOPE: Dictionary = {
	&"pelvis": 0.13, &"spine_01": 0.13, &"spine_03": 0.13, &"neck_01": 0.06,
	&"Head": 0.11, &"upperarm_l": 0.055, &"upperarm_r": 0.055,
	&"lowerarm_l": 0.05, &"lowerarm_r": 0.05, &"hand_l": 0.035, &"hand_r": 0.035,
	&"index_03_l": 0.03, &"index_03_r": 0.03, &"ring_03_l": 0.03, &"ring_03_r": 0.03,
	&"pinky_03_l": 0.03, &"pinky_03_r": 0.03, &"thumb_03_l": 0.03, &"thumb_03_r": 0.03,
	&"thigh_l": 0.075, &"thigh_r": 0.075, &"calf_l": 0.06, &"calf_r": 0.06,
	&"foot_l": 0.05, &"foot_r": 0.05, &"ball_l": 0.025, &"ball_r": 0.025,
}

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
	# A roll has no authored clip: it borrows Idle while the procedural tuck takes
	# over. A quick fade made the entry clip snap on the first frame (the run or
	# crouch arms/legs reset before the tuck covered them); the slowest allowed
	# fade hides that reset under the curl.
	&"roll": 2.50,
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
@onready var _roll_pivot: Node3D = $Body/RollPivot
@onready var _model_facing: Node3D = $Body/RollPivot/ModelFacing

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
var _hips_height: float = HIPS_HEIGHT
var _roll_angle: float = 0.0
var _roll_tuck: float = 0.0
var _roll_extension: float = 0.0
var _roll_arm_tuck: float = 0.0
var _roll_dive := false
## Last grounded pivot height, kept across the frame where _update_roll writes
## the standing fallback, so the dive can ease the airborne pivot down.
var _roll_pivot_previous: float = HIPS_HEIGHT
## Phase of the current roll tick, read by the grounding pass.
var _roll_phase: float = 0.0
var _roll_spinning := false
var _roll_envelope: Array[Dictionary] = []
## Frozen world travel direction of the somersault, and the axis it turns about in
## Body space. The body keeps the facing it entered with, so the axis is read from
## the direction rather than from a yaw that follows the travel.
var _roll_direction := Vector3.ZERO
var _roll_axis := Vector3.RIGHT
var _roll_entry_yaw: float = 0.0
var _roll_axis_locked := false
## Neutral global pose of the rig, captured once the idle clip first poses it. The
## procedural rolls aim every bone from this fixed pose so the tuck and the dive
## reach cannot change direction in a single frame.
var _roll_reference: Array[Transform3D] = []
var _head_bone: int = -1
var _lean_spine_bone: int = -1
var _lean_angle: float = 0.0
var _lean_offset: float = 0.0
var _lean_spine_translation := Vector3.ZERO
const LEAN_SPINE_BONES: Array[StringName] = [&"spine_01", &"spine_02", &"spine_03"]
const LEAN_SPINE_WEIGHTS: Array[float] = [0.25, 0.35, 0.40]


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
	if _skeleton != null:
		_head_bone = _skeleton.find_bone(&"Head")
		_lean_spine_bone = _skeleton.find_bone(&"spine_01")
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
	# The somersault turns about the real pelvis, so a tuck can curl the whole
	# body around it without the hips drifting.
	var pelvis := _skeleton.find_bone(&"pelvis")
	if pelvis >= 0:
		var pelvis_local := _model_facing.to_local(
			_skeleton.to_global(_skeleton.get_bone_global_pose(pelvis).origin))
		_hips_height = clampf(pelvis_local.y, HIPS_HEIGHT * 0.7, HIPS_HEIGHT * 1.3)
	_roll_pivot.position.y = _hips_height
	_roll_pivot.rotation.x = 0.0
	_model_facing.position.y = -_hips_height
	for bone_name: StringName in ROLL_ENVELOPE:
		var bone := _skeleton.find_bone(bone_name)
		if bone >= 0:
			_roll_envelope.append({"index": bone, "radius": ROLL_ENVELOPE[bone_name]})
	if _fps_torso:
		_fps_torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ready_to_animate = _build_tree()
	_update_visibility()
	if _ready_to_animate:
		_request_clip(IDLE, 1.0)
		_tree.advance(0.0)
		_roll_reference = DODGE_ROLL_POSE.capture_global_pose(_skeleton)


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
	# ModelFacing is anchored so the pelvis sits on the roll pivot; callers want
	# only the extra offset layered on that anchor.
	return _model_facing.position.y + _hips_height


func present(motion: Motion, local_velocity: Vector3, sprinting: bool,
		action_duration: float, delta: float, pose_phase: float = -1.0,
		prone_rising: bool = false, mantle_height: float = 0.0,
		roll_direction: Vector3 = Vector3.ZERO, dive_rolling: bool = false) -> void:
	if not _ready_to_animate:
		return
	_age += delta
	# The landing transition has to read the speed of the descent, and the first
	# frame back on the floor only reports the residual motion: keep the fastest
	# descent and reset it once airborne again.
	_remember_descent(local_velocity.y, motion)
	if motion != _motion:
		_change_motion(motion, roll_direction)
	var planar := Vector2(local_velocity.x, local_velocity.z)
	var speed := planar.length()
	_update_sprint_recovery(speed, sprinting)
	var clip := _select_clip(speed, local_velocity.y, sprinting, prone_rising, mantle_height)
	var target_rate := _clip_rate(clip, speed, action_duration)
	var changed := clip != _clip
	var rate := target_rate if changed else lerpf(_rate, target_rate, 1.0 - exp(-13.0 * delta))
	_request_clip(clip, rate)
	_update_facing(planar, delta)
	_update_roll(motion == Motion.ROLL, roll_direction, planar, pose_phase, delta,
		dive_rolling)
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


func _change_motion(motion: Motion, roll_direction: Vector3 = Vector3.ZERO) -> void:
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
	if motion == Motion.ROLL:
		_begin_roll_pose(roll_direction)
	if keep_exit and motion == Motion.GROUND:
		_righting_slide = true
	_update_visibility()


## Captures the facing the body enters the roll with and locks the tumble to the
## frozen travel direction, so forward, backward, lateral and diagonal dodges each
## turn the body toward the direction it actually travels without turning its yaw.
func _begin_roll_pose(world_direction: Vector3) -> void:
	_roll_axis_locked = false
	_roll_direction = Vector3.ZERO
	_roll_axis = Vector3.RIGHT
	_roll_extension = 0.0
	_roll_arm_tuck = 0.0
	_roll_dive = false
	_roll_entry_yaw = wrapf(global_rotation.y + _body.rotation.y, -PI, PI)
	_lock_roll_axis(world_direction)


## @param world_direction horizontal travel direction of the roll, in world space.
func _lock_roll_axis(world_direction: Vector3) -> void:
	var flat := Vector3(world_direction.x, 0.0, world_direction.z)
	if flat.length_squared() < 0.000001:
		return
	_roll_direction = flat.normalized()
	# Body's world yaw is held for the whole pose, so the axis stays put in the
	# world however the look turns the controller underneath it.
	_roll_axis = (Basis(Vector3.UP, -_roll_entry_yaw) \
		* _roll_direction.cross(Vector3.UP)).normalized()
	_roll_axis_locked = true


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
	_model_facing.position.y = -_hips_height + _residual_offset + blend_clearance


func _update_roll(rolling: bool, world_direction: Vector3, planar: Vector2,
		progress: float, delta: float, dive_rolling: bool) -> void:
	if rolling:
		if not _roll_axis_locked:
			_lock_roll_axis(world_direction)
		if not _roll_axis_locked:
			# Without a frozen controller direction (a replica), the observed travel
			# is locked once so a wall slide cannot turn the somersault mid-roll.
			_lock_roll_axis(global_basis * Vector3(planar.x, 0.0, planar.y))
		var phase := clampf(progress, 0.0, 1.0)
		_roll_phase = phase
		_roll_dive = dive_rolling
		# The eased turn starts and ends at rest, and the tuck leads the somersault
		# so the body is already balled up when it first tips onto the ground.
		# A dive first reaches along its travel: the somersault waits for the reach
		# so the anticipation is a stretch, not limbs flailing mid-turn.
		var turn_start := ROLL_DIVE_EXTEND_IN if dive_rolling else ROLL_LOW_TURN_START
		var turn := clampf((phase - turn_start) / (1.0 - turn_start), 0.0, 1.0)
		_roll_angle = -ROLL_TURN * smoothstep(0.0, 1.0, turn)
		# A dive holds its reach until the somersault is under way, then curls into
		# the same ball as the low roll. Its tuck window is wider: the support rolls
		# from the feet to the back and back onto the feet over more frames.
		var tuck_start := ROLL_DIVE_TUCK_START if dive_rolling else 0.0
		var tuck_in := ROLL_DIVE_TUCK_IN if dive_rolling else ROLL_TUCK_IN
		var tuck_out := ROLL_DIVE_TUCK_OUT if dive_rolling else ROLL_TUCK_OUT
		var release := 1.0 - smoothstep(1.0 - tuck_out, 1.0, phase)
		var curl := smoothstep(tuck_start, tuck_start + tuck_in, phase)
		if not dive_rolling:
			# A smoothstep lead-in keeps the first frames from lifting the body; the
			# rest is linear, so the envelope descent stays under the pivot easing
			# cap and the ball floats less while it forms. Same 0..1 endpoints.
			var switch := 0.12
			if phase > switch:
				var lead := smoothstep(0.0, tuck_in, switch)
				curl = lead + (1.0 - lead) \
					* clampf((phase - switch) / (tuck_in - switch), 0.0, 1.0)
		if dive_rolling:
			# Keep a residual ball at the last frame: the feet recover on the
			# settle, not during the last degrees of the somersault.
			release = ROLL_DIVE_EXIT_HOLD + (1.0 - ROLL_DIVE_EXIT_HOLD) * release
		else:
			release = ROLL_LOW_EXIT_HOLD + (1.0 - ROLL_LOW_EXIT_HOLD) * release
		_roll_tuck = curl * release
		_roll_extension = 0.0
		if dive_rolling:
			_roll_extension = smoothstep(0.0, ROLL_DIVE_EXTEND_IN, phase) \
				* (1.0 - smoothstep(ROLL_DIVE_TUCK_START,
					ROLL_DIVE_TUCK_START + ROLL_DIVE_TUCK_IN, phase))
			# The legs release first: the arms stay folded through the uncoil so the
			# hands cannot become the ground contact while the feet are still up.
			# They open only once the body is nearly upright, then settle.
			_roll_arm_tuck = smoothstep(tuck_start, tuck_start + tuck_in, phase) \
				* (1.0 - smoothstep(0.90, 1.0, phase))
		else:
			_roll_arm_tuck = _roll_tuck
		_roll_spinning = true
	elif _roll_spinning:
		if _roll_angle > -0.02:
			# The roll ended before it turned: there is no somersault to finish.
			_roll_angle = 0.0
			_roll_spinning = false
		else:
			# An interrupted roll (ledge, respawn) finishes forward instead of
			# rewinding the body, then settles upright.
			_roll_angle = maxf(-ROLL_TURN, _roll_angle - ROLL_TURN / ROLL_FINISH_TIME * delta)
			if _roll_angle <= -ROLL_TURN + 0.0005:
				_roll_angle = 0.0
				_roll_spinning = false
		var tuck_rate := ROLL_DIVE_SETTLE_RATE if _roll_dive else ROLL_SETTLE_RATE
		_roll_tuck = lerpf(_roll_tuck, 0.0, 1.0 - exp(-tuck_rate * delta))
		_roll_arm_tuck = lerpf(_roll_arm_tuck, 0.0,
			1.0 - exp(-(ROLL_ARM_SETTLE_RATE if _roll_dive else ROLL_SETTLE_RATE) * delta))
	else:
		var tuck_rate := ROLL_DIVE_SETTLE_RATE if _roll_dive else ROLL_SETTLE_RATE
		_roll_tuck = lerpf(_roll_tuck, 0.0, 1.0 - exp(-tuck_rate * delta))
		_roll_arm_tuck = lerpf(_roll_arm_tuck, 0.0,
			1.0 - exp(-(ROLL_ARM_SETTLE_RATE if _roll_dive else ROLL_SETTLE_RATE) * delta))
	if not rolling:
		_roll_extension = lerpf(_roll_extension, 0.0,
			1.0 - exp(-ROLL_SETTLE_RATE * delta))
	if _roll_tuck < 0.0005:
		_roll_tuck = 0.0
	if _roll_arm_tuck < 0.0005:
		_roll_arm_tuck = 0.0
	if _roll_extension < 0.0005:
		_roll_extension = 0.0
	# The somersault turns about the transverse horizontal axis of the travel, so a
	# backstep rolls backward and a lateral dodge cartwheels instead of yawing.
	_roll_pivot.basis = Basis(_roll_axis, _roll_angle)
	# Fallback height for the frames where the pose is not advanced (the visual
	# is hidden): _update_roll_grounding replaces it once the pose is applied.
	_roll_pivot_previous = _roll_pivot.position.y
	_roll_pivot.position.y = _hips_height
	if is_roll_visual_active():
		# The roll holds the world facing it entered with: the local yaw only
		# cancels a look rotation of the parent, so the tumble axis stays put.
		_body.rotation.y = wrapf(_roll_entry_yaw - global_rotation.y, -PI, PI)
	else:
		_roll_axis_locked = false
		_roll_direction = Vector3.ZERO


## Applies the procedural roll on the posed rig, capping the arm layer per bone
## and per tick. The cap only ever slows the arms by a frame; it never blocks the
## final pose and it never touches the leg/torso envelope.
func _apply_roll_pose() -> void:
	var before := {}
	for bone: StringName in ROLL_POSE_BONES:
		var index := _skeleton.find_bone(bone)
		if index >= 0:
			before[index] = _skeleton.get_bone_pose_rotation(index)
	DODGE_ROLL_POSE.apply(_skeleton, _roll_tuck, _roll_extension,
		_roll_axis.cross(Vector3.UP), _roll_reference, _roll_arm_tuck)
	for index: int in before:
		var applied := _skeleton.get_bone_pose_rotation(index)
		var step: float = before[index].angle_to(applied)
		if step > ROLL_POSE_MAX_STEP:
			_skeleton.set_bone_pose_rotation(index,
				before[index].slerp(applied, ROLL_POSE_MAX_STEP / step))


## Places the posed body on its envelope so the somersault rolls on the floor
## instead of spinning in the air. Runs after the animation advance, because it
## needs the posed skeleton. Only the tuck drives the contact: a dive reach is
## airborne, so grounding it by the extended limbs would drag the whole body down
## before the somersault has actually started.
func _update_roll_grounding() -> void:
	var spin := Basis(_roll_axis, _roll_angle)
	var facing := _model_facing.basis
	var offset := _model_facing.position
	var lowest := INF
	for entry in _roll_envelope:
		var point: Vector3 = offset + facing \
			* _skeleton.get_bone_global_pose(entry.index).origin
		lowest = minf(lowest, (spin * point).y - entry.radius)
	if lowest < INF:
		# The measured height only matters once the body is actually curled. A dive
		# reach is airborne: grounding it by the extended limbs made the whole body
		# dive and rise while the actor was still only starting its arc. The tuck
		# alone drives the contact, so the low roll keeps its exact old behaviour.
		var blend := smoothstep(0.0, 0.25, _roll_tuck)
		var height := lerpf(_hips_height, -lowest, blend)
		if _roll_dive and _roll_phase < ROLL_DIVE_AIR_END:
			# The launch arc is still in the air: reach the ball height by easing,
			# never by the single-frame support hand-over of the envelope.
			height = clampf(height, _roll_pivot_previous - ROLL_DIVE_AIR_PIVOT_STEP,
				_roll_pivot_previous + ROLL_DIVE_AIR_PIVOT_STEP)
		elif not _roll_dive:
			# A grounded low roll must never sink through the floor: the envelope
			# height is a hard lower bound. Its descent may lag (the body cannot be
			# pulled through the ground while being lifted), but a required rise is
			# followed at once, because lagging it would put the feet underground.
			height = maxf(-lowest, _roll_pivot_previous - ROLL_LOW_DESCENT_STEP)
		_roll_pivot.position.y = height


## @return the applied somersault pitch in radians: 0 when upright, negative
## toward a full forward turn (-ROLL_TURN).
func get_roll_rotation() -> float:
	return _roll_angle


## @return the frozen world travel direction of the somersault, or ZERO when no
## roll pose is active. The body does not turn its yaw toward it; the axis below
## is derived from it.
func get_roll_direction() -> Vector3:
	return _roll_direction


## @return the world axis the body somersaults about: the travel direction crossed
## with up. ZERO when no roll pose is active.
func get_roll_axis() -> Vector3:
	if _roll_direction.is_zero_approx():
		return Vector3.ZERO
	return _roll_direction.cross(Vector3.UP).normalized()


## @return the same tumble axis in Body space, i.e. the axis the RollPivot basis
## turns about. Constant for the whole roll.
func get_roll_local_axis() -> Vector3:
	return _roll_axis


## @return the model's world yaw captured when the last roll pose started. It is
## held for the whole pose, so a look change cannot turn the body or tilt the axis.
func get_roll_entry_yaw() -> float:
	return _roll_entry_yaw


## @return the procedural tuck amount currently applied to the rig, 0..1.
func get_roll_tuck_weight() -> float:
	return _roll_tuck


## @return the dive reach amount currently applied to the rig, 0..1. Exactly 0
## for every non-dive roll.
func get_roll_extension_weight() -> float:
	return _roll_extension


## @return the arm tuck amount currently applied to the rig, 0..1. A dive keeps
## the arms folded through the landing and opens them after the feet recover.
func get_roll_arm_tuck_weight() -> float:
	return _roll_arm_tuck


## @return true while the dive extension pose is applied to the rig.
func is_dive_pose() -> bool:
	return _roll_extension > ROLL_ACTIVE_THRESHOLD


## @return the current somersault pivot height above the actor origin, in meters.
## While rolling it is the measured height that keeps the envelope on the floor.
func get_roll_pivot_height() -> float:
	return _roll_pivot.position.y


## @return the pelvis height of the mounted rig, used as the untucked pivot.
func get_hips_height() -> float:
	return _hips_height


## @return true while the body is rolling or settling back to neutral.
func is_roll_visual_active() -> bool:
	return _roll_spinning or _roll_tuck > ROLL_ACTIVE_THRESHOLD \
		or _roll_extension > ROLL_ACTIVE_THRESHOLD


func get_skeleton() -> Skeleton3D:
	return _skeleton


## The actual posed head centre, including the roll pivot and grounded tuck.
## Empty visuals fall back to their own origin instead of exposing stale poses.
func get_head_global_position() -> Vector3:
	if _skeleton == null or _head_bone < 0:
		return global_position
	return _skeleton.to_global(_skeleton.get_bone_global_pose(_head_bone).origin)


## The visual head follows the authoritative lean reach. The pelvis, legs and
## capsule remain untouched; angle and offset are supplied by the same controller.
func set_lean_pose(angle: float, horizontal_offset: float) -> void:
	_lean_angle = angle
	_lean_offset = horizontal_offset


func _clear_lean_translation() -> void:
	if _lean_spine_bone < 0 or _lean_spine_translation.is_zero_approx():
		return
	_skeleton.set_bone_pose_position(_lean_spine_bone,
		_skeleton.get_bone_pose_position(_lean_spine_bone) - _lean_spine_translation)
	_lean_spine_translation = Vector3.ZERO


func _apply_upper_body_lean() -> void:
	if _lean_spine_bone < 0 or _motion == Motion.ROLL:
		return
	if absf(_lean_angle) < 0.0001 and absf(_lean_offset) < 0.0001:
		return
	var head_before := get_head_global_position()
	for index in LEAN_SPINE_BONES.size():
		var bone := _skeleton.find_bone(LEAN_SPINE_BONES[index])
		if bone >= 0:
			var authored := _skeleton.get_bone_pose_rotation(bone)
			_skeleton.set_bone_pose_rotation(bone,
				authored * Quaternion(Vector3.BACK,
					_lean_angle * LEAN_SPINE_WEIGHTS[index]))
	# Animation clips do not all place the head at the same height or facing.
	# Correct the residual in the spine's parent frame after the authored lean,
	# so its world-space horizontal displacement equals the collision-tested reach.
	var angular_delta := get_head_global_position() - head_before
	angular_delta.y = 0.0
	var desired_delta := global_basis.x * _lean_offset
	var correction_world := desired_delta - angular_delta
	var parent := _skeleton.get_bone_parent(_lean_spine_bone)
	var parent_basis := _skeleton.global_basis
	if parent >= 0:
		parent_basis *= _skeleton.get_bone_global_pose(parent).basis
	_lean_spine_translation = parent_basis.inverse() * correction_world
	_skeleton.set_bone_pose_position(_lean_spine_bone,
		_skeleton.get_bone_pose_position(_lean_spine_bone) + _lean_spine_translation)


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
	# First-person rolls still need the posed skeleton and its grounded pivot:
	# hiding the skin must not freeze the head that the camera follows.
	var poses_head := _motion == Motion.ROLL or _roll_spinning
	# The gait tree advances even in head-hidden first person so the same actual
	# animation playhead drives the contact event and the visible skeleton.
	var track_contacts := FOOT_CONTACTS.has(clip) and (drawable or foot_contact.has_connections())
	if drawable or track_contacts or poses_head:
		# Remove the previous frame's correction before evaluating a new authored
		# pose. Some clips animate only rotations, so relying on advance() to reset
		# bone positions would accumulate a translation every tick.
		_clear_lean_translation()
		if phase >= 0.0:
			_tree.set("parameters/Seek_%s/seek_request" % clip, duration * _phase)
		_tree.advance(delta)
		var poses_roll := _roll_tuck > 0.0005 or _roll_extension > 0.0005 \
			or _roll_arm_tuck > 0.0005
		if poses_roll:
			# Advancing rewrites every bone, so the roll pose lands on top of it.
			# The dive reach and the tuck are layered, reach first.
			_apply_roll_pose()
		_apply_upper_body_lean()
		if drawable:
			_update_fps_torso()
		if poses_roll and (drawable or poses_head):
			_update_roll_grounding()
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
	_swim_pose.stroke_strength = 1.0 if moving else 0.0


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
		Motion.ROLL: return IDLE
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
	if _motion == Motion.ROLL and clip == IDLE:
		return &"roll"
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
	if _motion == Motion.ROLL:
		# The roll keeps the facing it entered with: the somersault direction is
		# read from the frozen travel vector instead of turning the body toward it.
		return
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
