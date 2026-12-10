extends Control

const RTT_PRESETS := [0, 30, 60, 100, 150]

@onready var _session: ArenaNetworkSession = $Session
@onready var _panel: PanelContainer = $Menu
@onready var _rows: VBoxContainer = $Menu/Rows
@onready var _status: Label = $Status

var _name_field: LineEdit
var _address_field: LineEdit
var _port_field: SpinBox
var _host_button: Button
var _join_button: Button
var _leave_button: Button
var _resume_button: Button
var _reticle: GunplaySpreadReticle
var _hud: PlayerHud
var _prediction_toggle: CheckButton
var _projectile_network_toggle: CheckButton
var _rtt_field: OptionButton
var _jitter_field: SpinBox
var _loss_field: SpinBox
var _show_network := false
var _settings: SettingsMenu


func _ready() -> void:
	var title := Label.new()
	title.text = "Arena Lab · Multijoueur"
	title.add_theme_font_size_override("font_size", 25)
	_rows.add_child(title)
	_name_field = _field("Pseudo", "Joueur")
	_name_field.max_length = 24
	_address_field = _field("Adresse IP", "127.0.0.1")
	var port_row := _row("Port UDP")
	_port_field = SpinBox.new()
	_port_field.min_value = 1
	_port_field.max_value = 65535
	_port_field.value = ArenaNetworkSession.DEFAULT_PORT
	port_row.add_child(_port_field)
	_build_network_options()
	_host_button = _button("Héberger", _host)
	_join_button = _button("Rejoindre", _join)
	_resume_button = _button("Reprendre", _resume)
	_leave_button = _button("Se déconnecter", func(): _session.disconnect_session())
	_button("Paramètres", _show_settings)
	_button("Menu principal", func(): _open_solo("res://ui/menus/main_menu.tscn"))
	_settings = SettingsMenu.new()
	_settings.hide()
	_settings.closed.connect(func(): _panel.show())
	add_child(_settings)
	_session.status_changed.connect(_refresh)
	_refresh()
	_parse_arguments()


func _build_network_options() -> void:
	_prediction_toggle = CheckButton.new()
	_prediction_toggle.text = "Prédiction et interpolation réseau"
	_prediction_toggle.button_pressed = true
	_rows.add_child(_prediction_toggle)
	_projectile_network_toggle = CheckButton.new()
	_projectile_network_toggle.text = "Hôte : projectiles serveur expérimentaux"
	_rows.add_child(_projectile_network_toggle)
	_rtt_field = OptionButton.new()
	for value in RTT_PRESETS:
		_rtt_field.add_item("%d ms" % value)
	_row("RTT ajouté au client").add_child(_rtt_field)
	_jitter_field = SpinBox.new()
	_jitter_field.max_value = 60.0
	_jitter_field.suffix = " ms"
	_row("Jitter par sens").add_child(_jitter_field)
	_loss_field = SpinBox.new()
	_loss_field.max_value = 50.0
	_loss_field.suffix = " %"
	_row("Perte par sens").add_child(_loss_field)


func _apply_network_options() -> void:
	_session.legacy_network = not _prediction_toggle.button_pressed
	_session.conditions.configure(RTT_PRESETS[_rtt_field.selected],
		int(_jitter_field.value), _loss_field.value)


func _row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 100
	row.add_child(label)
	_rows.add_child(row)
	return row


func _field(title: String, value: String) -> LineEdit:
	var field := LineEdit.new()
	field.text = value
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(title).add_child(field)
	return field


func _button(title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	_rows.add_child(button)
	return button


func _host() -> void:
	_session.network_projectiles = _projectile_network_toggle.button_pressed
	_session.legacy_network = not _prediction_toggle.button_pressed
	_session.conditions.configure(0, 0, 0)
	_session.host(_name_field.text, int(_port_field.value))


func _join() -> void:
	_apply_network_options()
	_session.join(_name_field.text, _address_field.text.strip_edges(), int(_port_field.value))


func _show_settings() -> void:
	_panel.hide()
	_settings.show()


func _input(event: InputEvent) -> void:
	if _settings.visible:
		return
	if event.is_action_pressed(&"gunplay_statistics"):
		_show_network = not _show_network
		get_viewport().set_input_as_handled()
		return
	if _session.local_id == 0:
		return
	if not (event.is_action_pressed(&"release_mouse") or event.is_action_pressed(&"pause")):
		return
	if _panel.visible:
		_resume()
	else:
		var avatar := _session.players[_session.local_id]
		avatar.controls.set_suspended(true)
		avatar.controls.set_capture(false)
		_panel.show()
	get_viewport().set_input_as_handled()


func _resume() -> void:
	if _session.players.has(_session.local_id):
		var controls := _session.players[_session.local_id].controls
		controls.set_suspended(false)
		controls.set_capture(true)
		_panel.hide()


func _open_solo(scene: String) -> void:
	_session.disconnect_session()
	var result := get_tree().change_scene_to_file(scene)
	if result != OK:
		_status.text = "Impossible d’ouvrir la scène (%s)." % error_string(result)


func _refresh() -> void:
	var running := _session.is_running()
	_prediction_toggle.disabled = running
	_projectile_network_toggle.disabled = running
	_rtt_field.disabled = running
	_jitter_field.editable = not running
	_loss_field.editable = not running
	_host_button.disabled = running
	_join_button.disabled = running
	_leave_button.visible = running
	_resume_button.visible = _session.local_id != 0
	if _session.local_id == 0:
		if is_instance_valid(_reticle):
			_reticle.queue_free()
			_reticle = null
		if is_instance_valid(_hud):
			_hud.queue_free()
			_hud = null
		_panel.show()
	elif _session.message == "En jeu.":
		var local := _session.players[_session.local_id]
		if _reticle == null:
			_reticle = GunplaySpreadReticle.new()
			_reticle.weapon = local.weapon
			_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(_reticle)
		if _hud == null:
			_hud = PlayerHud.new()
			_hud.weapon = local.weapon
			_hud.duel = local.duel
			_hud.player = local.body
			add_child(_hud)
		if local.controls.is_captured():
			_panel.hide()
	print("%s %s · %d joueur(s)" % [_session.role, _session.message, _session.players.size()])


func _process(_delta: float) -> void:
	var role := _session.role if _session.is_running() else "Menu"
	var id := str(_session.local_id) if _session.local_id != 0 else "—"
	_status.text = "%s · %s\nID %s · Joueurs %d/2" % [role, _session.message, id, _session.players.size()]
	if _session.local_id != 0:
		var names := PackedStringArray()
		for avatar in _session.players.values():
			names.append(avatar.nickname)
		_status.text += "\n%s · %s Menu" % [", ".join(names), _key(&"pause")]
		_show_duel(_session.players[_session.local_id])
	_status.text += "\n%s · Diagnostic réseau" % _key(&"gunplay_statistics")
	if _show_network:
		_show_telemetry()


func _show_duel(_local: ArenaNetworkAvatar) -> void:
	_status.text += "\n%s Pistolet · %s P90 · %s Sniper · %s Ranger · %s Caméra · %s Viser · %s Recharger" % [
		_key(&"weapon_slot_1"), _key(&"weapon_slot_2"), _key(&"weapon_slot_3"), _key(&"holster_weapon"),
		_key(&"toggle_character_view"), _key(&"aim"), _key(&"reload")]


static func _key(action: StringName) -> String:
	return InputBindings.key_label(action)


func _show_telemetry() -> void:
	var rtt := _session.rtt_ms()
	var interval := _session.snapshot_interval_ms
	var rate := 1000.0 / interval if interval > 0.0 else 0.0
	_status.text += "\nFPS %d · RTT ENet %s · écho %s · simulation %.1f Hz" % [
		Engine.get_frames_per_second(), "%.0f ms" % rtt if rtt >= 0.0 else "—",
		"%d ms" % _session.latency_ms if _session.latency_ms >= 0 else "—", _session.simulation_hz]
	_status.text += "\nInstantanés %.1f Hz · %.1f ms · Lab +%d ms / ±%d ms / %.0f %%" % [
		rate, interval, _session.conditions.rtt_ms, _session.conditions.jitter_ms, _session.conditions.loss_percent]
	var actor := _session.players.get(_session.local_id) as ArenaNetworkAvatar
	var prediction := actor.prediction if actor != null else null
	if prediction != null:
		_status.text += "\nAttente %d · corrections %d · moy. %.3f m / max. %.3f m · rejeu %d" % [
			prediction.pending_commands, prediction.corrections,
			prediction.correction_sum / maxi(1, prediction.corrections), prediction.max_correction, prediction.last_replay]
	elif _session.legacy_network:
		_status.text += "\nMode historique : attente de l’état serveur"


func _parse_arguments() -> void:
	var args := OS.get_cmdline_user_args()
	var launch := ServerLaunchConfig.parse(args, ServerLaunchConfig.process_environment())
	if not launch.error.is_empty():
		push_error(launch.error)
		get_tree().quit(2)
		return
	_port_field.value = launch.port
	_session.version_gate.channel = launch.channel
	if launch.is_probe():
		_run_probe(launch)
		return
	var address := ""
	_projectile_network_toggle.button_pressed = args.has("--network-projectiles")
	_session.network_projectiles = _projectile_network_toggle.button_pressed
	for argument in args:
		if argument == "--legacy-network":
			_prediction_toggle.button_pressed = false
		elif argument.begins_with("--lab-rtt="):
			var index := RTT_PRESETS.find(int(argument.trim_prefix("--lab-rtt=")))
			_rtt_field.select(maxi(index, 0))
		elif argument.begins_with("--lab-jitter="):
			_jitter_field.value = float(argument.trim_prefix("--lab-jitter="))
		elif argument.begins_with("--lab-loss="):
			_loss_field.value = float(argument.trim_prefix("--lab-loss="))
		elif argument.begins_with("--name="):
			_name_field.text = argument.trim_prefix("--name=")
		elif argument.begins_with("--join="):
			address = argument.trim_prefix("--join=")
	if args.has("--server"):
		_start_dedicated_server(launch)
	elif not address.is_empty():
		_address_field.text = address
		_join()


func _start_dedicated_server(launch: ServerLaunchConfig) -> void:
	var result := _session.host("", int(_port_field.value), true)
	if result != OK:
		get_tree().quit(1)
		return
	print("Ostravon server %s · channel %s · release %s · UDP %d" % [
		BuildInfo.label(), launch.channel, launch.release if not launch.release.is_empty() else "-",
		launch.port])
	add_child(ServerTickMonitor.new())


func _run_probe(launch: ServerLaunchConfig) -> void:
	var probe := ServerProbe.new()
	add_child(probe)
	var healthy := await probe.run(_session.version_gate, launch.probe_address, launch.probe_port)
	get_tree().quit(0 if healthy else 1)
