extends CanvasLayer

const STATE_NAMES: Dictionary[FpsController.State, String] = {
	FpsController.State.IDLE: "Idle",
	FpsController.State.WALKING: "Walking",
	FpsController.State.SPRINTING: "Sprinting",
	FpsController.State.CROUCHED: "Crouched",
	FpsController.State.AIRBORNE: "Airborne",
	FpsController.State.SLIDING: "Sliding",
	FpsController.State.PRONE: "Prone",
	FpsController.State.LOWERING: "Lowering to prone",
	FpsController.State.RISING: "Rising from prone",
	FpsController.State.VAULTING: "Vaulting",
	FpsController.State.MANTLING: "Mantling",
	FpsController.State.DODGE_ROLL: "Dodge roll",
}

@export var player: FpsController

@onready var _readout: Label = $Hud/DiagnosticsColumn/Stats/Readout
@onready var _reticle: Label = $Hud/Reticle
@onready var _visual: CharacterVisual = player.get_node_or_null("CharacterVisual") as CharacterVisual if player != null else null


@onready var _column: VBoxContainer = $Hud/DiagnosticsColumn

var _weapon: GunplayWeapon
var _diagnostics := false


func _ready() -> void:
	($Hud as Control).theme = load("res://ui/design_system/ostravon_theme.tres") as Theme
	if not is_instance_valid(player):
		return
	_weapon = player.get_node_or_null("GunplayWeapon") as GunplayWeapon
	if _weapon:
		var spread := GunplaySpreadReticle.new()
		spread.name = "SpreadReticle"
		spread.weapon = _weapon
		spread.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(spread)
		_reticle.hide()


func diagnostics_column() -> VBoxContainer:
	return _column


func _input(event: InputEvent) -> void:
	# Shares F4 with the gunplay statistics without consuming the event.
	if event.is_action_pressed(&"gunplay_statistics"):
		_diagnostics = not _diagnostics


func _process(_delta: float) -> void:
	if not is_instance_valid(player):
		return
	_readout.get_parent().visible = _diagnostics
	if not _diagnostics:
		return
	var position := player.global_position
	var state := player.get_movement_state()
	var grounded := player.is_on_floor() and not player.is_parkouring()
	_readout.text = "MOUVEMENT  /  F4\nFPS %d  ·  Speed %.2f m/s\nPosition\n%.2f, %.2f, %.2f\n%s · %s" % [
		Engine.get_frames_per_second(), player.horizontal_speed,
		position.x, position.y, position.z, STATE_NAMES[state],
		"Grounded" if grounded else "In air",
	]
	if player.surface_motion_enabled and is_instance_valid(_weapon):
		_readout.text += "\nArme %s\nSprint cible %.2f m/s" % [
			"équipée" if _weapon.equipped else "rangée", player.effective_sprint_speed()]
	if _visual != null and _visual.animation_debug >= 0.5:
		_readout.text += "\nClip  %s\nCadence %.2f× · Phase %d%%\nCorrection vert. %+.3f m" % [
			_visual.get_requested_clip(), _visual.get_playback_rate(),
			roundi(_visual.get_animation_phase() * 100.0), _visual.get_vertical_correction(),
		]
