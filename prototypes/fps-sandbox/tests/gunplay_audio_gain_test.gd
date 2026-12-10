extends SceneTree
## Exercise the same presentation entry points used by local and remote weapons.

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var local := GunplayFeedback.new()
	root.add_child(local)
	var remote := GunplayFeedback.new()
	root.add_child(remote)
	var source := Node3D.new()
	root.add_child(source)
	remote.attach_observed_source(source)

	for feedback: GunplayFeedback in [local, remote]:
		var observed := feedback == remote
		var shot_voice: Node = feedback._world_audio if observed else feedback._audio
		var handling_voice: Node = feedback._world_handling_audio if observed else feedback._handling_audio
		var melee_voice: Node = feedback._world_melee_audio if observed else feedback._melee_audio
		var label := "Observed" if observed else "Local"
		feedback.shot({"weapon_slot": GunplayWeapon.Slot.PISTOL}, 0.0, 1.0, 1)
		_check_voice(shot_voice, &"Gunshots", 1.0, label + " pistol")
		_expect(shot_voice.stream == feedback._shot_banks[GunplayWeapon.Slot.PISTOL],
			label + " pistol retains its recorded stream")
		feedback.shot({"weapon_slot": GunplayWeapon.Slot.SMG}, 0.0, 0.5, 2)
		_check_voice(shot_voice, &"Gunshots", 0.5, label + " P90 at half gain")
		_expect(shot_voice.stream == feedback._shot_banks[GunplayWeapon.Slot.SMG],
			label + " P90 selects the correct bank")
		feedback.shot({"weapon_slot": GunplayWeapon.Slot.SNIPER}, 0.0, 1.0, 3)
		_expect(is_equal_approx(shot_voice.pitch_scale, 0.82), label + " sniper pitch remains unchanged")
		feedback.handling_cue(0.75)
		_check_voice(handling_voice, &"Handling", 0.75, label + " handling")
		feedback.melee(true, 0.4)
		_check_voice(melee_voice, &"Melee", 0.4, label + " melee")
		var previous: float = melee_voice.volume_db
		feedback.melee(false, 1.0)
		_expect(is_equal_approx(melee_voice.volume_db, previous), label + " missed melee leaves cue untouched")
		previous = shot_voice.volume_db
		feedback.shot({"weapon_slot": GunplayWeapon.Slot.PISTOL}, 0.0, 0.0, 4)
		_expect(is_equal_approx(shot_voice.volume_db, previous), label + " zero gain leaves cue untouched")
		if observed:
			_expect(shot_voice.get_parent() == source and handling_voice.get_parent() == source
				and melee_voice.get_parent() == source and feedback._audio.stream == null,
				"Observed cues use spatial voices and do not duplicate local audio")
		if DisplayServer.get_name() == "headless":
			_expect(not shot_voice.playing and not handling_voice.playing and not melee_voice.playing,
				label + " headless presentation does not start audio")

	local.free()
	remote.free()
	source.free()
	print("Gunplay audio gains: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_voice(voice: Node, bus: StringName, gain: float, label: String) -> void:
	_expect(voice.bus == bus and voice.stream != null
		and is_equal_approx(voice.volume_db, LabAudioMix.event_gain_db(bus, &"", gain)),
		"%s applies the shared event headroom (%.2f dB)" % [label, voice.volume_db])


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
