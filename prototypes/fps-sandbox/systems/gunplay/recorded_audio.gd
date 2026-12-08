class_name RecordedAudio
extends RefCounted
## Explicit imports are included by Godot exports. All third-party assets are
## documented in assets/audio/CREDITS.md and keep their original license.

const BANKS := {
	&"concrete": [
		preload("res://assets/audio/footsteps/concrete_dry/step_01.wav"),
		preload("res://assets/audio/footsteps/concrete_dry/step_02.wav"),
		preload("res://assets/audio/footsteps/concrete_dry/step_03.wav"),
		preload("res://assets/audio/footsteps/concrete_dry/step_04.wav"),
		preload("res://assets/audio/footsteps/concrete_dry/step_05.wav"),
		preload("res://assets/audio/footsteps/concrete_dry/step_06.wav"),
		preload("res://assets/audio/footsteps/concrete_dry/step_07.wav"),
		preload("res://assets/audio/footsteps/concrete_dry/step_08.wav"),
	],
	&"subway": [
		preload("res://assets/audio/footsteps/concrete/01-footstep_0.ogg"),
		preload("res://assets/audio/footsteps/concrete/02-footstep.ogg"),
		preload("res://assets/audio/footsteps/concrete/03-footstep.ogg"),
		preload("res://assets/audio/footsteps/concrete/04-footstep.ogg"),
		preload("res://assets/audio/footsteps/concrete/05-footstep.ogg"),
		preload("res://assets/audio/footsteps/concrete/06-footstep.ogg"),
	],
	&"body_impact": [
		preload("res://assets/audio/impacts/qubodupImpactMeat01.ogg"),
		preload("res://assets/audio/impacts/qubodupImpactMeat02.ogg"),
	],
	&"target_impact": [
		preload("res://assets/audio/impacts/clink1_0.wav"),
		preload("res://assets/audio/impacts/clink2.wav"),
		preload("res://assets/audio/impacts/clink3.wav"),
	],
	&"stone_impact": [
		preload("res://assets/audio/impacts/qubodupImpactStone.ogg"),
	],
	&"boots": [
		preload("res://assets/audio/footsteps/boots/0.ogg"),
		preload("res://assets/audio/footsteps/boots/1.ogg"),
		preload("res://assets/audio/footsteps/boots/2.ogg"),
		preload("res://assets/audio/footsteps/boots/3.ogg"),
		preload("res://assets/audio/footsteps/boots/4.ogg"),
		preload("res://assets/audio/footsteps/boots/5.ogg"),
		preload("res://assets/audio/footsteps/boots/6.ogg"),
		preload("res://assets/audio/footsteps/boots/7.ogg"),
		preload("res://assets/audio/footsteps/boots/8.ogg"),
	],
	&"grass": [
		preload("res://assets/audio/footsteps/grass/0.ogg"),
		preload("res://assets/audio/footsteps/grass/1.ogg"),
		preload("res://assets/audio/footsteps/grass/2.ogg"),
		preload("res://assets/audio/footsteps/grass/3.ogg"),
		preload("res://assets/audio/footsteps/grass/4.ogg"),
		preload("res://assets/audio/footsteps/grass/5.ogg"),
		preload("res://assets/audio/footsteps/grass/6.ogg"),
		preload("res://assets/audio/footsteps/grass/7.ogg"),
		preload("res://assets/audio/footsteps/grass/8.ogg"),
	],
	&"gravel": [
		preload("res://assets/audio/footsteps/gravel/0.ogg"),
		preload("res://assets/audio/footsteps/gravel/1.ogg"),
		preload("res://assets/audio/footsteps/gravel/2.ogg"),
		preload("res://assets/audio/footsteps/gravel/3.ogg"),
		preload("res://assets/audio/footsteps/gravel/4.ogg"),
		preload("res://assets/audio/footsteps/gravel/5.ogg"),
		preload("res://assets/audio/footsteps/gravel/6.ogg"),
		preload("res://assets/audio/footsteps/gravel/7.ogg"),
		preload("res://assets/audio/footsteps/gravel/8.ogg"),
		preload("res://assets/audio/footsteps/gravel/9.ogg"),
	],
	&"ice": [
		preload("res://assets/audio/footsteps/ice/01.ogg"),
		preload("res://assets/audio/footsteps/ice/02.ogg"),
		preload("res://assets/audio/footsteps/ice/03.ogg"),
		preload("res://assets/audio/footsteps/ice/04.ogg"),
		preload("res://assets/audio/footsteps/ice/05.ogg"),
	],
	&"leaves": [
		preload("res://assets/audio/footsteps/leaves/leaves01.ogg"),
		preload("res://assets/audio/footsteps/leaves/leaves02.ogg"),
	],
	&"metal": [
		preload("res://assets/audio/footsteps/metal/0.ogg"),
		preload("res://assets/audio/footsteps/metal/1.ogg"),
		preload("res://assets/audio/footsteps/metal/2.ogg"),
		preload("res://assets/audio/footsteps/metal/3.ogg"),
		preload("res://assets/audio/footsteps/metal/4.ogg"),
		preload("res://assets/audio/footsteps/metal/5.ogg"),
		preload("res://assets/audio/footsteps/metal/6.ogg"),
		preload("res://assets/audio/footsteps/metal/7.ogg"),
	],
	&"mud": [
		preload("res://assets/audio/footsteps/mud/mud02.ogg"),
	],
	&"sand": [
		preload("res://assets/audio/footsteps/sand/Fantozzi-SandL1.ogg"),
		preload("res://assets/audio/footsteps/sand/Fantozzi-SandL2.ogg"),
		preload("res://assets/audio/footsteps/sand/Fantozzi-SandL3.ogg"),
		preload("res://assets/audio/footsteps/sand/Fantozzi-SandR1.ogg"),
		preload("res://assets/audio/footsteps/sand/Fantozzi-SandR2.ogg"),
		preload("res://assets/audio/footsteps/sand/Fantozzi-SandR3.ogg"),
	],
	&"snow": [
		preload("res://assets/audio/footsteps/snow/01.ogg"),
		preload("res://assets/audio/footsteps/snow/02.ogg"),
		preload("res://assets/audio/footsteps/snow/03.ogg"),
		preload("res://assets/audio/footsteps/snow/04.ogg"),
		preload("res://assets/audio/footsteps/snow/05.ogg"),
	],
	&"stone": [
		preload("res://assets/audio/footsteps/stone/Fantozzi-StoneL1.ogg"),
		preload("res://assets/audio/footsteps/stone/Fantozzi-StoneL2.ogg"),
		preload("res://assets/audio/footsteps/stone/Fantozzi-StoneL3.ogg"),
		preload("res://assets/audio/footsteps/stone/Fantozzi-StoneR1.ogg"),
		preload("res://assets/audio/footsteps/stone/Fantozzi-StoneR2.ogg"),
		preload("res://assets/audio/footsteps/stone/Fantozzi-StoneR3.ogg"),
		preload("res://assets/audio/footsteps/stone/stone01.ogg"),
	],
	&"tile": [
		preload("res://assets/audio/footsteps/tile/0.ogg"),
		preload("res://assets/audio/footsteps/tile/1.ogg"),
		preload("res://assets/audio/footsteps/tile/2.ogg"),
		preload("res://assets/audio/footsteps/tile/3.ogg"),
		preload("res://assets/audio/footsteps/tile/4.ogg"),
		preload("res://assets/audio/footsteps/tile/5.ogg"),
		preload("res://assets/audio/footsteps/tile/6.ogg"),
		preload("res://assets/audio/footsteps/tile/7.ogg"),
		preload("res://assets/audio/footsteps/tile/8.ogg"),
	],
	&"water": [
		preload("res://assets/audio/footsteps/water/0.ogg"),
		preload("res://assets/audio/footsteps/water/1.ogg"),
		preload("res://assets/audio/footsteps/water/2.ogg"),
		preload("res://assets/audio/footsteps/water/3.ogg"),
		preload("res://assets/audio/footsteps/water/4.ogg"),
	],
	&"wood": [
		preload("res://assets/audio/footsteps/wood/0.ogg"),
		preload("res://assets/audio/footsteps/wood/1.ogg"),
		preload("res://assets/audio/footsteps/wood/2.ogg"),
		preload("res://assets/audio/footsteps/wood/3.ogg"),
		preload("res://assets/audio/footsteps/wood/4.ogg"),
		preload("res://assets/audio/footsteps/wood/5.ogg"),
		preload("res://assets/audio/footsteps/wood/6.ogg"),
		preload("res://assets/audio/footsteps/wood/7.ogg"),
		preload("res://assets/audio/footsteps/wood/8.ogg"),
	],
	&"pistol_shot": [
		preload("res://assets/audio/weapons/pistol/shot_1.wav"),
		preload("res://assets/audio/weapons/pistol/shot_2.wav"),
		preload("res://assets/audio/weapons/pistol/shot_3.wav"),
		preload("res://assets/audio/weapons/pistol/shot_4.wav"),
	],
	&"pistol_reload": [
		preload("res://assets/audio/weapons/pistol/reload.wav"),
	],
	&"smg_shot": [
		preload("res://assets/audio/weapons/smg/shot_1.wav"),
		preload("res://assets/audio/weapons/smg/shot_2.wav"),
		preload("res://assets/audio/weapons/smg/shot_3.wav"),
	],
	&"smg_reload": [
		preload("res://assets/audio/weapons/smg/reload.wav"),
	],
	&"metal_impact": [
		preload("res://assets/audio/impacts/qubodupImpactMetal.ogg"),
		preload("res://assets/audio/impacts/metal_hit_01.ogg"),
		preload("res://assets/audio/impacts/metal_hit_02.ogg"),
		preload("res://assets/audio/impacts/metal_hit_03.ogg"),
	],
	&"wood_impact": [
		preload("res://assets/audio/impacts/qubodupImpactWood.ogg"),
		preload("res://assets/audio/impacts/wood_hit_01.ogg"),
		preload("res://assets/audio/impacts/wood_hit_02.ogg"),
		preload("res://assets/audio/impacts/wood_hit_03.ogg"),
	],
	&"handling": [
		preload("res://assets/audio/impacts/keys_01.ogg"),
		preload("res://assets/audio/impacts/keys_02.ogg"),
	],
	&"click": [
		preload("res://assets/audio/impacts/misc_17.ogg"),
	],
}
const FOOTSTEPS := {
	&"generic": &"concrete", &"concrete": &"concrete", &"asphalt": &"concrete",
	&"metal": &"metal", &"wood": &"wood", &"glass": &"concrete", &"stone": &"stone",
	&"brick": &"stone", &"soil": &"mud", &"sand": &"sand", &"ice": &"ice",
	&"snow": &"snow", &"rubber": &"concrete", &"plastic": &"concrete", &"ceramic": &"concrete",
	&"fabric": &"leaves", &"gravel": &"gravel", &"grass": &"grass", &"mud": &"mud",
	&"composite": &"concrete", &"wet_tile": &"concrete", &"water": &"water",
}


static func randomizer(bank: StringName, pitch := 1.035, volume := 0.8) -> AudioStreamRandomizer:
	var result := AudioStreamRandomizer.new()
	result.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	result.random_pitch = pitch
	result.random_volume_offset_db = volume
	var clips: Array = BANKS[bank]
	for index in clips.size():
		result.add_stream(index, clips[index], 1.0)
	return result


static func footstep_bank(surface: StringName) -> StringName:
	return FOOTSTEPS.get(surface, &"concrete")


static func footstep_gain_db(bank: StringName) -> float:
	# These two quiet source banks need compensation to remain audible at
	# the same gait; preserve their original audio files.
	return 14.0 if bank in [&"mud", &"subway"] else 0.0
