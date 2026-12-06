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
}

@export var player: FpsController

@onready var _readout: Label = $Hud/Stats/Readout


func _process(_delta: float) -> void:
	if not is_instance_valid(player):
		return
	var position := player.global_position
	_readout.text = "FPS  %d\nSpeed  %.2f m/s\nPosition  %.2f, %.2f, %.2f\n%s  ·  %s" % [
		Engine.get_frames_per_second(), player.horizontal_speed,
		position.x, position.y, position.z, STATE_NAMES[player.get_movement_state()],
		"Grounded" if player.is_on_floor() else "In air",
	]
