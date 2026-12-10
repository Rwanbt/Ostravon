class_name GunplayConfig
extends Resource

@export var display_name := "Pistolet"
@export var viewmodel: PackedScene
@export var fire_clip: StringName = &"PistolArmature|Fire"
@export var reload_clip: StringName = &"PistolArmature|Reload"
@export var equip_clip: StringName = &"PistolArmature|Slide"
## Seconds the hand needs to bring this weapon down and out of the way. A switch
## spends it before the incoming weapon starts to rise.
@export_range(0.05, 1.20) var holster_time: float = 0.22
## Seconds the hand needs to bring this weapon up and ready. It reads as weight:
## the heavier the weapon, the longer the hand takes to raise it.
@export_range(0.10, 1.60) var draw_time: float = 0.40
@export var automatic := false
@export var reserve_capacity := 48
@export var aim_sensitivity := 1.0
@export var aim_recoil_scale := 0.30
@export var aim_recoil_return := 6.0
## Logical shot origin in the eye frame, at the hip and fully aimed. The server
## resolves obstruction from here, independently of the animated muzzle marker.
@export var hip_muzzle_offset := Vector3(0.16, -0.12, -0.51)
@export var aim_muzzle_offset := Vector3(0.0, -0.075, -0.51)

@export var base_damage: float = 25.0
@export var magazine_capacity: float = 12.0
@export var fire_rate: float = 5.0
@export var reload_time: float = 1.15
@export var weapon_range: float = 80.0
@export var recoil_vertical: float = 2.45
@export var recoil_horizontal: float = 0.48
@export var recoil_return: float = 10.0
@export var aim_speed: float = 12.0
@export var aim_fov: float = 56.0
@export_range(1.0, 8.0, 0.1) var scope_zoom: float = 1.0
@export var weapon_sway: float = 0.012
@export var recoil_camera: float = 0.55
@export var weapon_vertical_offset: float = 0.0
@export var weapon_depth_offset: float = 0.0
@export var arms_vertical_offset: float = 0.0
@export var arms_depth_offset: float = 0.0
@export var effects_intensity: float = 1.0
@export var sound_intensity: float = 1.0
@export var weapon_horizontal_offset: float = 0.0
@export var weapon_pitch_offset: float = 0.0
@export var weapon_yaw_offset: float = 0.0
@export var weapon_roll_offset: float = 0.0
@export var arms_horizontal_offset: float = 0.0
@export var support_horizontal_offset: float = 0.0
@export var support_vertical_offset: float = 0.0
@export var support_depth_offset: float = 0.0
@export var ads_eye_distance: float = 0.265
@export var viewmodel_debug: float = 0.0
@export var trigger_debug: float = 0.0
@export var head_multiplier: float = 2.0
@export var torso_multiplier: float = 1.0
@export var abdomen_multiplier: float = 0.9
@export var arm_multiplier: float = 0.75
@export var leg_multiplier: float = 0.75
@export var falloff_start: float = 15.0
@export var falloff_end: float = 50.0
@export var falloff_minimum: float = 0.5
@export var falloff_curve: Curve
@export var dummy_mode: float = 0.0
@export var dummy_speed: float = 2.2
@export var dummy_path: float = 6.0
@export var dummy_health: float = 100.0
@export var dummy_respawn: float = 2.0
@export var show_hitboxes: float = 0.0

@export_group("Projectile gameplay")
@export var projectile_profile: ProjectileProfile = ProjectileProfile.new()

@export_group("Movement combat")
@export var spread_base: float = 0.24
@export var spread_ads_retained: float = 0.26
@export var spread_per_shot: float = 0.27
@export var spread_limit: float = 2.5
@export var spread_recovery: float = 0.8
@export var motion_gunplay_debug: float = 0.0
@export var idle_spread: float = 1.0
@export var idle_recoil: float = 1.0
@export var idle_sway: float = 1.0
@export var idle_stability: float = 1.0
@export var moving_spread: float = 1.28
@export var moving_recoil: float = 1.08
@export var moving_sway: float = 1.22
@export var moving_stability: float = 0.93
@export var sprint_spread: float = 2.7
@export var sprint_recoil: float = 1.5
@export var sprint_sway: float = 2.1
@export var sprint_stability: float = 0.55
@export var crouch_spread: float = 0.74
@export var crouch_recoil: float = 0.84
@export var crouch_sway: float = 0.73
@export var crouch_stability: float = 1.16
@export var slide_spread: float = 2.05
@export var slide_recoil: float = 1.36
@export var slide_sway: float = 1.65
@export var slide_stability: float = 0.63
@export var prone_spread: float = 0.52
@export var prone_recoil: float = 0.7
@export var prone_sway: float = 0.52
@export var prone_stability: float = 1.24
@export var air_spread: float = 2.5
@export var air_recoil: float = 1.45
@export var air_sway: float = 1.72
@export var air_stability: float = 0.58


func capacity() -> int:
	return maxi(1, roundi(magazine_capacity))


func damage_at(distance: float, zone: StringName) -> float:
	var end := maxf(falloff_start + 0.01, falloff_end)
	var phase := clampf(inverse_lerp(falloff_start, end, distance), 0.0, 1.0)
	var curve_phase := clampf(falloff_curve.sample_baked(phase), 0.0, 1.0) if falloff_curve else phase
	var multiplier := 1.0
	match zone:
		&"head": multiplier = head_multiplier
		&"torso": multiplier = torso_multiplier
		&"abdomen": multiplier = abdomen_multiplier
		&"arm": multiplier = arm_multiplier
		&"leg": multiplier = leg_multiplier
	return base_damage * multiplier * lerpf(1.0, falloff_minimum, curve_phase)
