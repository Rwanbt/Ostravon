class_name LabSpatialAudio
extends RefCounted
## Experimental spatial presentation only: distances are calibration targets,
## not physical hearing limits or authoritative gameplay rules.

# Preserve the established footstep reference; other spatial cues cannot
# amplify their own event level at short distance.
# All distances are metres (one Godot unit = one metre).
const PROFILES := {
	&"Gunshots": {"unit_size": 8.0, "max_distance": 250.0, "near_gain_db": 0.0},
	&"Footsteps": {"unit_size": 10.0, "max_distance": 25.0, "near_gain_db": 24.0},
	&"BodyHits": {"unit_size": 3.0, "max_distance": 40.0, "near_gain_db": 0.0},
	&"TargetHits": {"unit_size": 5.0, "max_distance": 100.0, "near_gain_db": 0.0},
	&"WorldImpacts": {"unit_size": 4.0, "max_distance": 80.0, "near_gain_db": 0.0},
	&"Reloads": {"unit_size": 2.0, "max_distance": 25.0, "near_gain_db": 0.0},
	&"Handling": {"unit_size": 1.5, "max_distance": 15.0, "near_gain_db": 0.0},
	&"Melee": {"unit_size": 2.0, "max_distance": 20.0, "near_gain_db": 0.0},
}


static func configure(voice: AudioStreamPlayer3D, category: StringName) -> void:
	var profile: Dictionary = PROFILES[category]
	voice.bus = category
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	voice.unit_size = profile.unit_size
	voice.max_distance = profile.max_distance
	apply_event_gain(voice, voice.volume_db)
	# Preserve the engine's existing distance-dependent spectral treatment.
	voice.attenuation_filter_cutoff_hz = 5000.0
	voice.attenuation_filter_db = -24.0


static func apply_event_gain(voice: AudioStreamPlayer3D, gain_db: float) -> void:
	var profile: Dictionary = PROFILES[voice.bus]
	voice.volume_db = gain_db
	# Godot caps attenuation + volume_db, not attenuation alone. A fixed
	# absolute cap would flatten quieter event gains at close range.
	voice.max_db = gain_db + float(profile.near_gain_db)
