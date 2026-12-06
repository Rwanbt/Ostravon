class_name MovementProfiles
extends RefCounted

## Experimental movement profiles for the F1 tuning panel.
##
## This module is the single source of truth for the shipped profile values.
## The panel owns presentation, the controller owns physics, and this class
## only carries the data so tests can compare profiles without a scene.

const ORIGINAL: StringName = &"original"
const DYNAMIC: StringName = &"dynamic"
const REALISTIC: StringName = &"realistic"
const HYBRID: StringName = &"hybrid"
const CUSTOM: StringName = &"custom"

## Historical P0.2 values. The three visual parameters did not exist in P0.2 and
## reset to a neutral value so the reference profile reproduces P0.2 behaviour.
const PROFILE_P02: Dictionary[StringName, float] = {
	&"walk_speed": 4.5,
	&"sprint_speed": 7.5,
	&"acceleration": 20.0,
	&"deceleration": 18.0,
	&"mouse_sensitivity": 0.12,
	&"air_control": 0.35,
	&"base_fov": 75.0,
	&"head_bob_intensity": 0.0,
	&"sprint_fov": 75.0,
	&"stair_camera_smoothing": 0.0,
}

const PROFILE_DYNAMIC: Dictionary[StringName, float] = {
	&"walk_speed": 5.2,
	&"sprint_speed": 9.0,
	&"acceleration": 34.0,
	&"deceleration": 24.0,
	&"mouse_sensitivity": 0.13,
	&"air_control": 0.5,
	&"base_fov": 82.0,
	&"head_bob_intensity": 0.014,
	&"sprint_fov": 92.0,
	&"stair_camera_smoothing": 0.55,
}

const PROFILE_REALISTIC: Dictionary[StringName, float] = {
	&"walk_speed": 3.6,
	&"sprint_speed": 6.2,
	&"acceleration": 11.0,
	&"deceleration": 14.0,
	&"mouse_sensitivity": 0.1,
	&"air_control": 0.18,
	&"base_fov": 70.0,
	&"head_bob_intensity": 0.02,
	&"sprint_fov": 77.0,
	&"stair_camera_smoothing": 0.85,
}

## Weighted compromise between Dynamique and Réaliste: keeps most of the
## realistic inertia while restoring enough acceleration and aim response to
## stop the character from stalling at stair risers.
const PROFILE_HYBRID: Dictionary[StringName, float] = {
	&"walk_speed": 4.4,
	&"sprint_speed": 7.5,
	&"acceleration": 19.0,
	&"deceleration": 17.0,
	&"mouse_sensitivity": 0.115,
	&"air_control": 0.3,
	&"base_fov": 74.0,
	&"head_bob_intensity": 0.017,
	&"sprint_fov": 82.0,
	&"stair_camera_smoothing": 0.72,
}

const BUILTIN: Dictionary[StringName, Dictionary] = {
	ORIGINAL: PROFILE_P02,
	DYNAMIC: PROFILE_DYNAMIC,
	REALISTIC: PROFILE_REALISTIC,
	HYBRID: PROFILE_HYBRID,
}

const NAMES: Dictionary[StringName, String] = {
	ORIGINAL: "Original P0.2",
	DYNAMIC: "Dynamique",
	REALISTIC: "Réaliste",
	HYBRID: "Ostravon Hybrid",
	CUSTOM: "personnalisé",
}


static func values(profile_id: StringName) -> Dictionary:
	return BUILTIN.get(profile_id, {})


static func display_name(profile_id: StringName) -> String:
	return NAMES.get(profile_id, "personnalisé")
