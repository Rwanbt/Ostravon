extends Control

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
	_host_button = _button("Héberger", _host)
	_join_button = _button("Rejoindre", _join)
	_resume_button = _button("Reprendre", _resume)
	_leave_button = _button("Se déconnecter", func(): _session.disconnect_session())
	_button("Arena Lab solo", func(): _open_solo("res://labs/arena_lab/arena_lab.tscn"))
	_button("Movement Lab et Gunplay Lab", func(): _open_solo("res://labs/movement_lab/movement_lab.tscn"))
	_session.status_changed.connect(_refresh)
	_refresh()
	_parse_arguments()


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
	_session.host(_name_field.text, int(_port_field.value))


func _join() -> void:
	_session.join(_name_field.text, _address_field.text.strip_edges(), int(_port_field.value))


func _input(event: InputEvent) -> void:
	if _session.local_id == 0 or not event.is_action_pressed(&"release_mouse"):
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
		_status.text = "Impossible d’ouvrir le laboratoire (%s)." % error_string(result)


func _refresh() -> void:
	var running := _session.is_running()
	_host_button.disabled = running
	_join_button.disabled = running
	_leave_button.visible = running
	_resume_button.visible = _session.local_id != 0
	if _session.local_id == 0:
		if is_instance_valid(_reticle):
			_reticle.queue_free()
			_reticle = null
		_panel.show()
	elif _session.message == "En jeu.":
		var local := _session.players[_session.local_id]
		if _reticle == null:
			_reticle = GunplaySpreadReticle.new()
			_reticle.weapon = local.weapon
			_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(_reticle)
		if local.controls.is_captured():
			_panel.hide()
	print("%s %s · %d joueur(s)" % [_session.role, _session.message, _session.players.size()])


func _process(_delta: float) -> void:
	var role := _session.role if _session.is_running() else "Menu"
	var id := str(_session.local_id) if _session.local_id != 0 else "—"
	var latency := ("%d ms" % _session.latency_ms) if _session.latency_ms >= 0 else "—"
	_status.text = "%s · %s\nID %s · Joueurs %d/2 · Écho commande %s" % [
		role, _session.message, id, _session.players.size(), latency]
	if _session.local_id != 0:
		var names := PackedStringArray()
		for avatar in _session.players.values():
			names.append(avatar.nickname)
		_status.text += "\n%s · Échap Menu" % ", ".join(names)
		_show_duel(_session.players[_session.local_id])
		if _session.snapshot_interval_ms > 0.0:
			var interval := _session.snapshot_interval_ms
			_status.text += "\nInstantanés %.1f Hz · intervalle %.0f ms" % [1000.0 / interval, interval]


func _show_duel(local: ArenaNetworkAvatar) -> void:
	var duel := local.duel
	var weapon := local.weapon
	var ammo := "%d / %d" % [weapon.ammo.loaded, weapon.ammo.reserve]
	if not weapon.equipped:
		ammo += " · rangé"
	elif weapon.reload_remaining > 0.0:
		ammo += " · rechargement"
	_status.text += "\n%.0f / %.0f PV · Pistolet %s · Élim. %d · Morts %d" % [
		ceilf(duel.health), duel.maximum_health, ammo, duel.eliminations, duel.deaths]
	if duel.health <= 0.0:
		_status.text += "\nRéapparition dans %.1f s" % duel.respawn_remaining
	elif duel.protection_remaining > 0.0:
		_status.text += "\nProtection %.1f s" % duel.protection_remaining
	_status.text += "\n1 / 0 Équiper / Ranger · Clic droit ADS · R Recharger"


func _parse_arguments() -> void:
	var args := OS.get_cmdline_user_args()
	var address := ""
	for argument in args:
		if argument.begins_with("--port="):
			var port := argument.trim_prefix("--port=")
			if not port.is_valid_int() or int(port) < 1 or int(port) > 65535:
				push_error("Port UDP invalide.")
				get_tree().quit(2)
				return
			_port_field.value = int(port)
		elif argument.begins_with("--name="):
			_name_field.text = argument.trim_prefix("--name=")
		elif argument.begins_with("--join="):
			address = argument.trim_prefix("--join=")
	if args.has("--server"):
		var result := _session.host("", int(_port_field.value), true)
		if result != OK:
			get_tree().quit(1)
	elif not address.is_empty():
		_address_field.text = address
		_join()
