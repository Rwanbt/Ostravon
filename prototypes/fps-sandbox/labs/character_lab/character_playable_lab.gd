extends Node3D
## Local presentation experiment only. Existing FPS controller, collision
## capsule and animation driver remain authoritative. Optional unarmed FPV.
## No multiplayer or personalized weapon viewmodel qualification.
const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const Profile = preload("res://systems/character/human_character_profile.gd")
const WORKSHOP: String = "res://labs/character_lab/character_workshop.tscn"
const Fpv = preload("res://systems/character/animation/human_fpv_visibility.gd")
const Bridge = preload("res://systems/character/animation/human_live_pose_bridge.gd")
@export var profile_path: String = "user://ostravon_character_profile_v1.json"
@export_range(1,8) var fibers_per_root: int = 4
@export var use_gpu: bool = true
@export var capture_on_enter: bool = true
@export var prepare_source_async: bool = true
var return_scene: String = WORKSHOP:
	set(value):
		return_scene = value
		if is_instance_valid(_return_button):
			_return_button.text = "Retour à la création" if value!=WORKSHOP else "Retour à l’atelier"
var profile: RefCounted
var avatar: Avatar
var pose_bridge: RefCounted
var fallback_reason: String = ""
var _draw_layers: Dictionary = {}
var _ready_lab: bool = false
var _status_label: Label
var _return_button: Button
var _lod_toggle: CheckBox
var _lod_status: Label
var _fpv_toggle: CheckBox
var _torso_toggle: CheckBox
var _arms_toggle: CheckBox
var _fpv_status: Label
var _fpv: Fpv
var _fpv_originals: Dictionary = {}
var _fpv_active: bool = false
var _arms_safe_frames: int = 0
var _pose_updates: int = 0
var _pending_avatar: Avatar
var _pending_profile: RefCounted
@onready var player: FpsController = $Player
@onready var visual: CharacterVisual = $Player/CharacterVisual
@onready var local_input: LocalFpsInput = $Player/LocalInput
@onready var presentation: FpsPresentation = $Player/Presentation
@onready var model_facing: Node3D = $Player/CharacterVisual/Body/RollPivot/ModelFacing

func _ready() -> void:
	# Presentation samples its AnimationTree at priority 10. Our consumer
	# must run afterwards, without selecting or advancing donor clips.
	process_physics_priority = 30
	process_priority = 30
	player.set_spawn_transform($Spawn.global_transform)
	_collect_draw_layers()
	_build_overlay()
	_ready_lab = true
	if profile==null and not profile_path.is_empty():
		profile = Profile.load_profile(profile_path)
	if profile!=null:
		_request_avatar(profile)
	else:
		fallback_reason = "Aucun profil chargé"
	if capture_on_enter:
		local_input.activate()
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	_sync_visibility()
	_update_status()

func set_profile(source: RefCounted) -> bool:
	var candidate: RefCounted = source.snapshot() if source!=null and source.has_method("snapshot") else null
	if candidate==null:
		return false
	if not _ready_lab:
		profile = candidate
		return true
	return _request_avatar(candidate)

func _request_avatar(candidate: RefCounted) -> bool:
	_cancel_pending()
	if prepare_source_async and use_gpu and candidate.advanced_groom!=null and RenderingServer.get_current_rendering_method()=="forward_plus":
		var next := Avatar.new()
		next.share_prepared_hair = true
		model_facing.add_child(next)
		next.hide()
		if next.begin_profile_async(candidate,fibers_per_root):
			_pending_avatar = next
			_pending_profile = candidate
			_update_status()
			return true
		next.free()
		# Unsupported grooms retain the normal synchronous fallback.
	if not _prepare_avatar(candidate):
		return false
	profile = candidate
	return true

func _cancel_pending() -> void:
	if is_instance_valid(_pending_avatar):
		_pending_avatar.free()
	_pending_avatar = null
	_pending_profile = null

func _poll_pending() -> void:
	if not is_instance_valid(_pending_avatar):
		return
	var state: String = _pending_avatar.poll_profile_async()
	if state=="preparing":
		return
	if state!="ready":
		_cancel_pending()
		fallback_reason = "Préparation capillaire refusée · représentation précédente conservée"
		_update_status()
		return
	var next: Avatar = _pending_avatar
	var candidate: RefCounted = _pending_profile
	_pending_avatar = null
	_pending_profile = null
	if _install_avatar(next):
		profile = candidate

func _prepare_avatar(candidate: RefCounted) -> bool:
	var next := Avatar.new()
	next.share_prepared_hair = true
	model_facing.add_child(next)
	next.hide()
	if not next.initialize_profile(candidate,fibers_per_root,use_gpu,true):
		next.free()
		fallback_reason = "Préparation du profil refusée"
		_update_status()
		return false
	return _install_avatar(next)

func _install_avatar(next: Avatar) -> bool:
	var bridge: RefCounted = Bridge.new()
	if not bridge.bind(visual.get_skeleton(),next.skeleton) or not bridge.apply() or not next.publish_pose():
		next.free()
		fallback_reason = "Correspondance du squelette refusée"
		_update_status()
		return false
	_release_fpv()
	if is_instance_valid(avatar):
		avatar.free()
	avatar = next
	_fpv_toggle.disabled = false
	_torso_toggle.disabled = not _fpv_toggle.button_pressed
	_arms_toggle.disabled = not (_fpv_toggle.button_pressed and _torso_toggle.button_pressed)
	if _fpv_toggle.button_pressed and not _prepare_fpv():
		_fpv_toggle.set_pressed_no_signal(false)
	_lod_toggle.disabled = avatar.hair_mode!="gpu_ribbon_rigid"
	if _lod_toggle.button_pressed and not avatar.prepare_hair_lods("user://ostravon_avatar_lod_v1.bin"):
		_lod_toggle.set_pressed_no_signal(false)
	pose_bridge = bridge
	fallback_reason = ""
	_pose_updates = 1
	_sync_visibility()
	_update_status()
	return true

func _collect_draw_layers() -> void:
	_draw_layers.clear()
	for node: Node in model_facing.find_children("*","MeshInstance3D",true,false):
		var mesh: MeshInstance3D = node
		_draw_layers[mesh] = {"layers":mesh.layers,"shadow":mesh.cast_shadow}

func _prepare_fpv() -> bool:
	_release_fpv()
	if not is_instance_valid(avatar):
		return false
	var candidate := Fpv.new()
	if not candidate.prepare(avatar.body,Fpv.BODY_BELOW_NECK if _arms_toggle.button_pressed and _torso_toggle.button_pressed else Fpv.TORSO_LEGS if _torso_toggle.button_pressed else Fpv.LEGS):
		_fpv_status.text = "FPV refusée · "+candidate.reason
		return false
	_fpv = candidate
	# Hair/attachments are children of HumanBody and inherit its visibility.
	# Face meshes are siblings; the derived legs are also a sibling.
	for node: Node in avatar.model.find_children("*","MeshInstance3D",true,false):
		if node==avatar.body or node.name in ["HumanEyes","HumanBrows","HumanLashes","HumanTeeth"]:
			_fpv_originals[node] = node.visible
	_fpv_status.text = "FPV expérimentale · corps préparé" if candidate.status().arms else "FPV expérimentale · torse et jambes préparés" if candidate.status().torso else "FPV expérimentale · jambes préparées"
	return true

func _release_fpv() -> void:
	_restore_avatar_draw()
	if _fpv!=null:
		_fpv.clear()
		_fpv = null
	_fpv_originals.clear()
	_fpv_active = false
	_arms_safe_frames = 0

func _restore_avatar_draw() -> void:
	for node: MeshInstance3D in _fpv_originals:
		if is_instance_valid(node):
			node.visible = _fpv_originals[node]

func _toggle_fpv(enabled: bool) -> void:
	_torso_toggle.disabled = not enabled
	_arms_toggle.disabled = not (enabled and _torso_toggle.button_pressed)
	if enabled:
		if not _prepare_fpv():
			_fpv_toggle.set_pressed_no_signal(false)
	else:
		_release_fpv()
		_fpv_status.text = "FPV : mannequin standard"
	_sync_visibility()

func _toggle_torso(enabled: bool) -> void:
	_arms_toggle.disabled = not enabled or not _fpv_toggle.button_pressed
	if not enabled:
		_arms_toggle.set_pressed_no_signal(false)
	if _fpv_toggle.button_pressed and not _prepare_fpv():
		_torso_toggle.set_pressed_no_signal(false)
		if not _prepare_fpv():
			_fpv_toggle.set_pressed_no_signal(false)
			_torso_toggle.disabled = true
	_sync_visibility()

func _toggle_arms(_enabled: bool) -> void:
	if _fpv_toggle.button_pressed and _torso_toggle.button_pressed and not _prepare_fpv():
		_arms_toggle.set_pressed_no_signal(false)
		_toggle_torso(true)
	_sync_visibility()

func _eligible_fpv() -> bool:
	if _torso_toggle.button_pressed:
		var weapon: GunplayWeapon = player.get_node_or_null("GunplayWeapon") as GunplayWeapon
		if (is_instance_valid(weapon) and weapon.equipped) or player.get_movement_state() not in [FpsController.State.IDLE,FpsController.State.WALKING,FpsController.State.SPRINTING]:
			return false
	return _fpv!=null and is_instance_valid(avatar) and pose_bridge!=null and presentation.get_camera_view()==FpsPresentation.CameraView.TRUE_FIRST_PERSON and player.get_movement_state() in [FpsController.State.IDLE,FpsController.State.WALKING,FpsController.State.SPRINTING,FpsController.State.CROUCHED,FpsController.State.AIRBORNE] and visual._lower_mesh.visible

func _sync_visibility() -> void:
	var shared: bool = is_instance_valid(avatar) and pose_bridge!=null and presentation.get_camera_view()==FpsPresentation.CameraView.THIRD_PERSON
	_fpv_active = false
	if _fpv!=null:
		_fpv_active = _fpv.update(get_viewport().get_camera_3d(),_eligible_fpv())
		var arms: bool = _fpv.status().get("arms",false)
		# Enter an experimental full candidate only after several successive
		# safe evaluations; unsafe poses always revert immediately.
		if arms:
			_arms_safe_frames = mini(_arms_safe_frames+1,6) if _fpv_active else 0
			if _arms_safe_frames<6:
				_fpv_active = false
				if is_instance_valid(_fpv.node()):
					_fpv.node().hide()
		_fpv_status.text = ("FPV : corps et bras" if arms else "FPV : torse et jambes" if _torso_toggle.button_pressed else "FPV : jambes personnalisées") if _fpv_active else "FPV : repli · "+(_fpv.reason if not _fpv.reason.is_empty() else "stabilisation")
	if _fpv_active:
		for node: MeshInstance3D in _fpv_originals:
			if is_instance_valid(node):
				node.hide()
	else:
		_restore_avatar_draw()
	if is_instance_valid(avatar):
		avatar.visible = shared or _fpv_active
	for node: MeshInstance3D in _draw_layers:
		if is_instance_valid(node):
			# Preserve visible flags: CharacterVisual uses them to sample poses.
			node.layers = 0 if shared or _fpv_active else _draw_layers[node].layers
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if shared or _fpv_active else _draw_layers[node].shadow

func _physics_process(delta: float) -> void:
	if not _ready_lab:
		return
	if is_instance_valid(avatar) and pose_bridge!=null and (presentation.get_camera_view()==FpsPresentation.CameraView.THIRD_PERSON or _eligible_fpv()):
		if pose_bridge.apply() and avatar.publish_pose(delta):
			_pose_updates += 1
		else:
			pose_bridge = null
			fallback_reason = "Pose refusée · mannequin conservé"
			_update_status()
	_sync_visibility()

func _process(_delta: float) -> void:
	if _ready_lab:
		_poll_pending()
		_sync_visibility()
		if is_instance_valid(avatar) and _lod_toggle.button_pressed:
			avatar.update_hair_lod(get_viewport().get_camera_3d())
			var report: Dictionary = avatar.hair_lod_status()
			_lod_status.text = "LOD expérimental : %s · %d fibres"%[report.state,report.visible_fibers]

func _toggle_lod(enabled: bool) -> void:
	if not is_instance_valid(avatar):
		_lod_toggle.set_pressed_no_signal(false)
		return
	if enabled:
		if not avatar.prepare_hair_lods("user://ostravon_avatar_lod_v1.bin"):
			_lod_toggle.set_pressed_no_signal(false)
	else:
		avatar.disable_hair_lods()
		_lod_status.text = "LOD : fibres complètes"


func _build_overlay() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var panel := VBoxContainer.new()
	panel.position = Vector2(16,16)
	canvas.add_child(panel)
	var title := Label.new()
	title.text = "OSTRAVON · ESSAI JOUABLE DU PERSONNAGE"
	panel.add_child(title)
	var help := Label.new()
	var toggle: String = "Vue FPS / TPS"
	for event: InputEvent in InputMap.action_get_events(&"toggle_character_view"):
		if event is InputEventKey:
			toggle = event.as_text()+" : "+toggle
			break
	help.text = "Déplacements / saut / sprint : commandes FPS habituelles\n"+toggle+" · Échap : libérer la souris\nProfil TPS · FPV personnalisée expérimentale · cheveux rigides"
	panel.add_child(help)
	_status_label = Label.new()
	panel.add_child(_status_label)
	_lod_toggle = CheckBox.new()
	_lod_toggle.text = "LOD automatique (exp.)"
	_lod_toggle.disabled = true
	_lod_toggle.toggled.connect(_toggle_lod)
	panel.add_child(_lod_toggle)
	_lod_status = Label.new()
	_lod_status.text = "LOD : fibres complètes"
	panel.add_child(_lod_status)
	_fpv_toggle = CheckBox.new()
	_fpv_toggle.text = "Jambes personnalisées en FPV (exp.)"
	_fpv_toggle.disabled = true
	_fpv_toggle.toggled.connect(_toggle_fpv)
	panel.add_child(_fpv_toggle)
	_torso_toggle = CheckBox.new()
	_torso_toggle.text = "Inclure le torse (sans arme, exp.)"
	_torso_toggle.disabled = true
	_torso_toggle.toggled.connect(_toggle_torso)
	panel.add_child(_torso_toggle)
	_arms_toggle = CheckBox.new()
	_arms_toggle.text = "Inclure les bras (sans arme, exp.)"
	_arms_toggle.disabled = true
	_arms_toggle.toggled.connect(_toggle_arms)
	panel.add_child(_arms_toggle)
	_fpv_status = Label.new()
	_fpv_status.text = "FPV : mannequin standard"
	panel.add_child(_fpv_status)
	_return_button = Button.new()
	_return_button.text = "Retour à l’atelier"
	_return_button.pressed.connect(return_to_workshop)
	panel.add_child(_return_button)

func _update_status() -> void:
	if not is_instance_valid(_status_label):
		return
	if is_instance_valid(_pending_avatar):
		_status_label.text = "Préparation capillaire · représentation précédente conservée"
		return
	if is_instance_valid(avatar) and pose_bridge!=null:
		var report: Dictionary = avatar.status()
		_status_label.text = "Profil partagé · %s · %d fibres"%[report.hair_mode,report.source_count]
		if not report.fallback_reason.is_empty():
			_status_label.text += " · "+report.fallback_reason
	else:
		_status_label.text = "Mannequin de secours · "+fallback_reason

func status() -> Dictionary:
	return {"ready":_ready_lab,"shared_avatar":is_instance_valid(avatar) and pose_bridge!=null,
		"avatar_visible":is_instance_valid(avatar) and avatar.visible,"fallback_reason":fallback_reason,"pose_updates":_pose_updates,"preparing_avatar":is_instance_valid(_pending_avatar),"fpv_active":_fpv_active,"fpv":_fpv.status() if _fpv!=null else {}}

func _exit_tree() -> void:
	_release_fpv()

func return_to_workshop() -> Error:
	local_input.set_suspended(true)
	local_input.set_capture(false)
	var tree: SceneTree = get_tree()
	var restore: Callable = _restore_workshop.bind(tree,profile_path)
	tree.scene_changed.connect(restore,CONNECT_ONE_SHOT)
	var target: String = return_scene if return_scene=="res://labs/character_lab/player_character_creator.tscn" else WORKSHOP
	var result: Error = tree.change_scene_to_file(target)
	if result!=OK:
		tree.scene_changed.disconnect(restore)
		local_input.set_suspended(false)
	return result

static func _restore_workshop(tree: SceneTree, path: String) -> void:
	var hub: Node = tree.current_scene
	if is_instance_valid(hub) and hub.scene_file_path==WORKSHOP and not path.is_empty() and FileAccess.file_exists(path):
		hub.profile_path = path
		hub.load_profile()
