class_name GunplayHandling
extends RefCounted

enum Stance { IDLE, MOVING, SPRINT, CROUCH, SLIDE, PRONE, AIR, HANDS_BUSY }

const ADS_TIME_SCALE: float = 1.8
const LABELS: Array[String] = ["Immobile", "Marche/course", "Sprint", "Accroupi",
	"Glissade", "Allongé/rampement", "En l’air", "Mains occupées"]
var stance: Stance = Stance.IDLE
var modifiers := Vector4.ONE
var aim_fraction: float = 0.0
var accumulated: float = 0.0
var _aim_progress: float = 0.0


static func stance_for(state: FpsController.State) -> Stance:
	match state:
		FpsController.State.IDLE: return Stance.IDLE
		FpsController.State.WALKING: return Stance.MOVING
		FpsController.State.SPRINTING: return Stance.SPRINT
		FpsController.State.CROUCHED: return Stance.CROUCH
		FpsController.State.SLIDING: return Stance.SLIDE
		FpsController.State.PRONE: return Stance.PRONE
		FpsController.State.AIRBORNE: return Stance.AIR
		_: return Stance.HANDS_BUSY


func advance(delta: float, state: Stance, speed_ratio: float, aiming: bool, config: GunplayConfig) -> void:
	stance = state
	var speed := clampf(speed_ratio, 0.0, 1.35)
	var speed_scale := Vector4(1.0 + 0.32 * speed, 1.0 + 0.18 * speed,
		1.0 + 0.34 * speed, 1.0 - 0.18 * speed)
	# Keep the last posture's calibration when the gun is down and its controls are temporarily unavailable.
	var desired := _stance_multipliers(config) * speed_scale if stance != Stance.HANDS_BUSY else modifiers
	modifiers = modifiers.lerp(desired, 1.0 - exp(-10.0 * delta))
	var stability := clampf(sqrt(maxf(modifiers.w, 0.0)), 0.55, 1.5)
	var aim_rate := config.aim_speed * stability if aiming else config.aim_speed
	_aim_progress = move_toward(_aim_progress, float(aiming), aim_rate * delta / ADS_TIME_SCALE)
	aim_fraction = smoothstep(0.0, 1.0, _aim_progress)
	accumulated = move_toward(minf(accumulated, config.spread_limit), 0.0, config.spread_recovery * delta)


func spread(config: GunplayConfig) -> float:
	var aim_strength := clampf(aim_fraction * modifiers.w, 0.0, 1.0)
	return minf(35.0, (config.spread_base + accumulated) * modifiers.x
		* lerpf(1.0, config.spread_ads_retained, aim_strength))


func sample(direction: Vector3, degrees: float, radius_sample: float, angle_sample: float) -> Vector3:
	if degrees <= 0.0:
		return direction
	var up := Vector3.RIGHT if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
	var frame := Basis.looking_at(direction, up)
	var radius := sqrt(radius_sample) * tan(deg_to_rad(degrees))
	var angle := angle_sample * TAU
	return (direction + (frame.x * cos(angle) + frame.y * sin(angle)) * radius).normalized()


func record_shot(config: GunplayConfig) -> void:
	accumulated = minf(config.spread_limit, accumulated + config.spread_per_shot)


func reset() -> void:
	_aim_progress = 0.0
	aim_fraction = 0.0
	accumulated = 0.0
	modifiers = Vector4.ONE


func _stance_multipliers(config: GunplayConfig) -> Vector4:
	match stance:
		Stance.IDLE: return Vector4(config.idle_spread, config.idle_recoil, config.idle_sway, config.idle_stability)
		Stance.MOVING: return Vector4(config.moving_spread, config.moving_recoil, config.moving_sway, config.moving_stability)
		Stance.SPRINT: return Vector4(config.sprint_spread, config.sprint_recoil, config.sprint_sway, config.sprint_stability)
		Stance.CROUCH: return Vector4(config.crouch_spread, config.crouch_recoil, config.crouch_sway, config.crouch_stability)
		Stance.SLIDE: return Vector4(config.slide_spread, config.slide_recoil, config.slide_sway, config.slide_stability)
		Stance.PRONE: return Vector4(config.prone_spread, config.prone_recoil, config.prone_sway, config.prone_stability)
		Stance.AIR: return Vector4(config.air_spread, config.air_recoil, config.air_sway, config.air_stability)
		_: return Vector4.ONE

