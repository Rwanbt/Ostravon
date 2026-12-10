extends CanvasLayer

@export var weapon: GunplayWeapon
var _status: Label
var _details: Label
var _curve: GunplayFalloffPlot
var _expanded := false
var _diagnostics_panel: PanelContainer
var _status_panel: PanelContainer
var _stack: VBoxContainer
const COLUMN := preload("res://ui/hud/diagnostics_column.gd")


func _ready() -> void:
	var movement := get_parent().get_node_or_null("FpsDebugHud")
	var column: VBoxContainer
	if is_instance_valid(movement) and movement.has_method("diagnostics_column"):
		column = movement.diagnostics_column()
	if not is_instance_valid(column):
		column = COLUMN.new()
		column.theme = load("res://ui/design_system/ostravon_theme.tres") as Theme
		add_child(column)
	_stack = VBoxContainer.new()
	_stack.name = "GunplayDiagnostics"
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_theme_constant_override(&"separation", 8)
	column.add_child(_stack)
	_diagnostics_panel = _panel()
	var contents := VBoxContainer.new()
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_theme_constant_override(&"separation", 6)
	_diagnostics_panel.add_child(contents)
	_details = _label(contents)
	_curve = GunplayFalloffPlot.new()
	_curve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curve.custom_minimum_size = Vector2(0, 98)
	_curve.config = weapon.config if is_instance_valid(weapon) else null
	contents.add_child(_curve)
	_status_panel = _panel()
	_status = _label(_status_panel)
	_status_panel.hide()
	_diagnostics_panel.hide()


func _exit_tree() -> void:
	# The shared column belongs to the movement layer, not this CanvasLayer.
	if is_instance_valid(_stack):
		_stack.queue_free()


func _process(_delta: float) -> void:
	if not is_instance_valid(weapon) or not is_instance_valid(_stack):
		return
	_curve.config = weapon.config
	# Weapon and ammunition belong to the player HUD; this layer is diagnostic.
	_status_panel.visible = false
	_diagnostics_panel.visible = _expanded
	var last := weapon.last_impact
	if weapon.equipped:
		var extra := "  ·  Rechargement" if weapon.reload_remaining > 0.0 else ""
		_status.text = "%s  %s%s" % [weapon.config.display_name, weapon.ammo_status(), extra]
	if weapon.config.trigger_debug >= 0.5:
		_status_panel.visible = true
		if not weapon.equipped:
			_status.text = "%s rangé" % weapon.config.display_name
		var reason := _trigger_status()
		if not reason.is_empty():
			_status.text += "\n" + reason
	if weapon.config.motion_gunplay_debug >= 0.5 and weapon.equipped:
		var handling := weapon.handling
		var modifiers := handling.modifiers
		_status.text += "\n%s  ·  dispersion %.2f°\nD %.2f× · R %.2f×\nB %.2f× · S %.2f×" % [
			GunplayHandling.LABELS[handling.stance], handling.spread(weapon.config),
			modifiers.x, modifiers.y, modifiers.z, modifiers.w]
	if _expanded:
		_update_details(last)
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
		GunplayWeapon.FireStatus.PROJECTILE_LIMIT: return "Tir refusé · limite du laboratoire"
	return ""


func _update_details(last: Dictionary) -> void:
	var accuracy := 100.0 * weapon.hits / maxi(1, weapon.shots)
	var duration := maxf(1.0 / 60.0, weapon.elapsed - weapon.first_shot_time)
	var dps := weapon.total_damage / duration if weapon.first_shot_time >= 0.0 else 0.0
	var kill := "%.2f s" % weapon.kill_time if weapon.kill_time >= 0.0 else "—"
	_details.text = "TIR  /  F4\nTirs %d  ·  Impacts %d  ·  %.0f %%
Dégâts %.1f  ·  DPS %.1f  ·  Élimination %s" % [
		weapon.shots, weapon.hits, accuracy, weapon.total_damage, dps, kill]
	if is_instance_valid(weapon.projectile_manager):
		var manager := weapon.projectile_manager
		_details.text += "\nSol : %s\nGravité : %.2f m/s²%s" % [CombatSurface.profile(weapon.player.ground_surface)["label"], absf(weapon.player.get_gravity().y), "\nFlottaison" if weapon.player.floating_prone else ("\nNage (%.2f m)" % weapon.player.swim_depth if weapon.player.swimming else "")]
		_details.text += "\nMode : %s · En vol : %d" % ["Projectiles" if manager.enabled else "Hitscan", manager.active.size()]
		_details.text += "\nRequêtes/tick : %d · Pic : %d\nP95/P99 : %.2f/%.2f ms" % [manager.last_tick_queries, manager.peak_active, manager.simulation_p95_usec / 1000.0, manager.simulation_p99_usec / 1000.0]
		if manager.is_replaying():
			_details.text += "\nRelecture visuelle (sans dégâts ni munition)"
		var event := manager.last_event
		if event.has("flight_time"):
			_details.text += "\nDernier vol : %.3f s · %.1f m\nSurface : %s" % [event["flight_time"], event["distance"], event.get("surface", event.get("kind", &""))]
	if not last.is_empty():
		var hp := "  ·  %.0f PV" % last.health if last.health >= 0.0 else ""
		var zone: String = {"head": "tête", "torso": "torse", "abdomen": "abdomen",
			"arm": "bras", "leg": "jambes", "plate": "cible"}.get(String(last.zone), "cible")
		_details.text += "
%s · %.1f dégâts\nDistance %.1f m%s" % [zone, last.damage, last.distance, hp]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"gunplay_statistics"):
		_expanded = not _expanded
	elif event.is_action_pressed(&"gunplay_reset_statistics") and _expanded:
		weapon.reset_statistics()
	else:
		return
	get_viewport().set_input_as_handled()


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"DiagnosticsPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(panel)
	return panel


func _label(parent: Control) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme_type_variation = &"MetricLabel"
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_constant_override("line_spacing", 1)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label
