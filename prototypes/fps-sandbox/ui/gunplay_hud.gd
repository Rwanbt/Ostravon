extends CanvasLayer

@export var weapon: GunplayWeapon
var _status: Label
var _details: Label
var _mark: Label
var _curve: GunplayFalloffPlot
var _expanded := false


func _ready() -> void:
	_status = _label(Vector2(17, 119))
	_details = _label(Vector2(17, 169))
	_mark = _label(Vector2.ZERO)
	_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mark.add_theme_font_size_override("font_size", 25)
	_curve = GunplayFalloffPlot.new()
	_curve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curve.position = Vector2(17, 253)
	_curve.config = weapon.config
	_curve.hide()
	add_child(_curve)


func _process(_delta: float) -> void:
	if not is_instance_valid(weapon):
		return
	_status.visible = weapon.equipped
	_details.visible = _expanded
	_curve.visible = _expanded
	_mark.visible = weapon.equipped and weapon.hit_flash > 0.0 and weapon.config.effects_intensity > 0.0
	var last := weapon.last_impact
	if _mark.visible:
		_mark.text = "✦" if last.get("zone") == &"head" else "×"
		var strength := clampf(weapon.hit_flash / 0.16, 0.0, 1.0)
		var tint := Color(1.0, 0.58, 0.24) if last.get("zone") == &"head" else Color.WHITE
		tint.a = smoothstep(0.0, 0.64, strength) * minf(weapon.config.effects_intensity, 1.0)
		_mark.modulate = tint
		_mark.size = _mark.get_minimum_size()
		_mark.pivot_offset = _mark.size * 0.5
		_mark.scale = Vector2.ONE * (0.90 + strength * 0.36)
		_mark.position = get_viewport().get_visible_rect().get_center() - _mark.pivot_offset
	if weapon.equipped:
		var extra := "  ·  Rechargement" if weapon.reload_remaining > 0.0 else ""
		_status.text = "Pistolet  %d / %d%s" % [weapon.ammo.loaded, weapon.ammo.reserve, extra]
		if weapon.config.infinite_ammo >= 0.5:
			_status.text = "Pistolet  ∞" + extra
	if weapon.config.trigger_debug >= 0.5:
		_status.visible = true
		if not weapon.equipped:
			_status.text = "Pistolet rangé"
		var reason := _trigger_status()
		if not reason.is_empty():
			_status.text += "\n" + reason
	if weapon.config.motion_gunplay_debug >= 0.5 and weapon.equipped:
		var handling := weapon.handling
		var modifiers := handling.modifiers
		_status.text += "\n%s  ·  dispersion %.2f°\nD %.2f×  ·  R %.2f×  ·  B %.2f×  ·  S %.2f×" % [
			GunplayHandling.LABELS[handling.stance], handling.spread(weapon.config),
			modifiers.x, modifiers.y, modifiers.z, modifiers.w]
	if _expanded:
		_details.position.y = maxf(169.0, _status.position.y + _status.get_minimum_size().y + 13.0) if _status.visible else 169.0
		_update_details(last)
		_curve.position.y = maxf(253.0, _details.position.y + _details.get_minimum_size().y + 16.0)
		_curve.queue_redraw()


func _trigger_status() -> String:
	match weapon.fire_status:
		GunplayWeapon.FireStatus.BUFFERED: return "Tir en attente"
		GunplayWeapon.FireStatus.COOLDOWN: return "Tir expiré pendant la cadence"
		GunplayWeapon.FireStatus.EMPTY: return "Tir refusé · chargeur vide"
		GunplayWeapon.FireStatus.STOWED: return "Tir refusé · arme rangée"
		GunplayWeapon.FireStatus.RELOADING: return "Tir refusé · rechargement"
		GunplayWeapon.FireStatus.INCOMPATIBLE: return "Tir refusé · posture ou action"
		GunplayWeapon.FireStatus.CAPTURE_LOST: return "Appui annulé · contrôle interrompu"
	return ""


func _update_details(last: Dictionary) -> void:
	var accuracy := 100.0 * weapon.hits / maxi(1, weapon.shots)
	var duration := maxf(1.0 / 60.0, weapon.elapsed - weapon.first_shot_time)
	var dps := weapon.total_damage / duration if weapon.first_shot_time >= 0.0 else 0.0
	var kill := "%.2f s" % weapon.kill_time if weapon.kill_time >= 0.0 else "—"
	_details.text = "Tirs %d  ·  Impacts %d  ·  %.0f %%
Dégâts %.1f  ·  DPS %.1f  ·  Élimination %s" % [
		weapon.shots, weapon.hits, accuracy, weapon.total_damage, dps, kill]
	if not last.is_empty():
		var hp := "  ·  %.0f PV" % last.health if last.health >= 0.0 else ""
		var zone: String = {"head": "tête", "torso": "torse", "abdomen": "abdomen",
			"arm": "bras", "leg": "jambes", "plate": "cible"}.get(String(last.zone), "cible")
		_details.text += "
%s  ·  %.1f dégâts  ·  %.1f m%s" % [zone, last.damage, last.distance, hp]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"gunplay_statistics"):
		_expanded = not _expanded
	elif event.is_action_pressed(&"gunplay_reset_statistics") and _expanded:
		weapon.reset_statistics()
	else:
		return
	get_viewport().set_input_as_handled()


func _label(at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.07, 0.09))
	add_child(label)
	return label
