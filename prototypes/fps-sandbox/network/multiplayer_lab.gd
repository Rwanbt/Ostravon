extends Control

const RTT_PRESETS := [0, 30, 60, 100, 150]
const MAIN_MENU := "res://ui/menus/main_menu.tscn"
const THEME_PATH := "res://ui/design_system/ostravon_theme.tres"
const HEADER_SCENE := "res://ui/design_system/menu_header.tscn"
const BACKDROP := "res://ui/design_system/assets/industrial_scene.svg"
const MENU_MARGIN := 24.0
const MENU_MAX_SIZE := Vector2(940.0, 560.0)
const SINGLE_COLUMN_WIDTH := 850.0

## Release owed by a B press that changed the session menu. In game the menu
## resumes on that release, never on the press: B is also the gameplay crouch
## button, so handing control back while it is still held fed crouch to the
## player. A press that only left a text field owes a swallowed release.
enum BackRelease { NONE, SWALLOW, RESUME }

@onready var _session: ArenaNetworkSession = $Session
@onready var _panel: PanelContainer = $Menu
@onready var _rows: VBoxContainer = $Menu/Scroll/Rows
@onready var _status: Label = $Status

var _name_field: LineEdit
var _address_field: LineEdit
var _port_field: SpinBox
var _map_field: OptionButton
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
var _cards: GridContainer
var _menu_status: Label
var _backdrop: TextureRect
var _dim: ColorRect
var _menu_focus: Control
var _keyboard: OnScreenKeyboard
var _back_release_intent := BackRelease.NONE


func _ready() -> void:
	MenuFocus.install_gamepad_ui_actions()
	theme = load(THEME_PATH) as Theme
	_build_backdrop()
	_build_session_menu()
	_settings = SettingsMenu.new()
	_settings.hide()
	_settings.closed.connect(_restore_menu)
	add_child(_settings)
	_keyboard = OnScreenKeyboard.new()
	_keyboard.name = "OnScreenKeyboard"
	add_child(_keyboard)
	get_viewport().size_changed.connect(_resize_menu)
	_resize_menu()
	_session.status_changed.connect(_refresh)
	_refresh()
	_parse_arguments()


func _build_backdrop() -> void:
	_backdrop = TextureRect.new()
	_backdrop.name = "SessionBackdrop"
	_backdrop.texture = load(BACKDROP) as Texture2D
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	move_child(_backdrop, 0)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim = ColorRect.new()
	_dim.name = "SessionDim"
	_dim.color = Color("111417a0")
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	move_child(_dim, 1)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.hide()


func _build_session_menu() -> void:
	var header := (load(HEADER_SCENE) as PackedScene).instantiate() as Control
	header.set("brand_text", "OSTRAVON")
	header.set("context_text", "ARENA LAB / SESSION")
	_rows.add_child(header)
	var title := Label.new()
	title.text = "Multijoueur"
	title.theme_type_variation = &"HeadingLabel"
	_rows.add_child(title)
	_cards = GridContainer.new()
	_cards.columns = 2
	_cards.add_theme_constant_override("h_separation", 16)
	_cards.add_theme_constant_override("v_separation", 12)
	_rows.add_child(_cards)
	var connection := _card("01 / Connexion")
	var network := _card("02 / Réseau expérimental")
	_build_connection(connection)
	_build_network_options(network)
	_menu_status = Label.new()
	_menu_status.name = "SessionStatus"
	_menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu_status.theme_type_variation = &"MutedLabel"
	_rows.add_child(_menu_status)
	var actions := HFlowContainer.new()
	actions.alignment = FlowContainer.ALIGNMENT_END
	_rows.add_child(actions)
	_resume_button = _button("Reprendre", _resume, actions, &"PrimaryButton")
	_leave_button = _button("Se déconnecter", func(): _session.disconnect_session(), actions)
	_button("Paramètres", _show_settings, actions)
	_button("Menu principal", func(): _open_solo(MAIN_MENU), actions, &"GhostButton")


func _card(caption: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"AnalyticPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_child(panel)
	var content := VBoxContainer.new()
	panel.add_child(content)
	var heading := Label.new()
	heading.text = caption
	heading.theme_type_variation = &"AccentLabel"
	content.add_child(heading)
	content.add_child(HSeparator.new())
	return content


func _build_connection(parent: VBoxContainer) -> void:
	_name_field = _field("Pseudo", "Joueur", parent)
	_name_field.max_length = 24
	_address_field = _field("Adresse IP", "127.0.0.1", parent)
	var port_row := _row("Port UDP", parent)
	_port_field = SpinBox.new()
	_port_field.min_value = 1
	_port_field.max_value = 65535
	_port_field.value = ArenaNetworkSession.DEFAULT_PORT
	_port_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_row.add_child(_port_field)
	var map_row := _row("Carte de l’hôte", parent)
	_map_field = OptionButton.new()
	_map_field.add_item("Arena PvP")
	_map_field.add_item("Open World Lab")
	_map_field.tooltip_text = "En rejoignant, la carte active du serveur est chargée automatiquement."
	_map_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_row.add_child(_map_field)
	var actions := HFlowContainer.new()
	parent.add_child(actions)
	_join_button = _button("Rejoindre", _join, actions, &"PrimaryButton")
	_host_button = _button("Héberger", _host, actions)


func _build_network_options(parent: VBoxContainer) -> void:
	_prediction_toggle = CheckButton.new()
	_prediction_toggle.text = "Prédiction et interpolation réseau"
	_prediction_toggle.button_pressed = true
	parent.add_child(_prediction_toggle)
	_projectile_network_toggle = CheckButton.new()
	_projectile_network_toggle.text = "Hôte : projectiles serveur expérimentaux"
	parent.add_child(_projectile_network_toggle)
	_rtt_field = OptionButton.new()
	for value in RTT_PRESETS:
		_rtt_field.add_item("%d ms" % value)
	_row("RTT ajouté au client", parent).add_child(_rtt_field)
	_jitter_field = SpinBox.new()
	_jitter_field.max_value = 60.0
	_jitter_field.suffix = " ms"
	_row("Jitter par sens", parent).add_child(_jitter_field)
	_loss_field = SpinBox.new()
	_loss_field.max_value = 50.0
	_loss_field.suffix = " %"
	_row("Perte par sens", parent).add_child(_loss_field)


func _resize_menu() -> void:
	var viewport_size := get_viewport_rect().size
	var target := (viewport_size - Vector2.ONE * MENU_MARGIN * 2.0).clamp(
		Vector2(0, 0), MENU_MAX_SIZE)
	_panel.offset_left = -target.x * 0.5
	_panel.offset_right = target.x * 0.5
	_panel.offset_top = -target.y * 0.5
	_panel.offset_bottom = target.y * 0.5
	_cards.columns = 1 if viewport_size.x < SINGLE_COLUMN_WIDTH else 2


func _restore_menu() -> void:
	var was_visible := _panel.visible
	_panel.show()
	_update_menu_background()
	# The on-screen keyboard owns the focus while it is open: a network status
	# refresh must not close it or steal its focus.
	if _keyboard != null and _keyboard.is_open():
		return
	# A status refresh while the menu is already open must not steal the focus
	# from a text field the player is editing.
	if was_visible and MenuFocus.owns_focus(_panel, get_viewport().gui_get_focus_owner()):
		return
	var target := _menu_focus
	if not MenuFocus.is_focusable(target):
		target = _resume_button if _resume_button.visible else _join_button
	if MenuFocus.is_focusable(target):
		target.grab_focus()
	else:
		MenuFocus.focus_first(_panel)


func _remember_menu_focus() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and (_panel == focus or _panel.is_ancestor_of(focus)):
		_menu_focus = focus


func _apply_network_options() -> void:
	_session.legacy_network = not _prediction_toggle.button_pressed
	_session.conditions.configure(RTT_PRESETS[_rtt_field.selected],
		int(_jitter_field.value), _loss_field.value)


func _row(title: String, parent: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 115
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	parent.add_child(row)
	return row


func _field(title: String, value: String, parent: VBoxContainer) -> LineEdit:
	var field := LineEdit.new()
	field.text = value
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(title, parent).add_child(field)
	return field


func _button(title: String, action: Callable, parent: Container,
		variation: StringName = &"Button") -> Button:
	var button := Button.new()
	button.text = title
	button.theme_type_variation = variation
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _host() -> void:
	_session.select_world_lab(_map_field.selected == 1)
	_session.network_projectiles = _projectile_network_toggle.button_pressed
	_session.legacy_network = not _prediction_toggle.button_pressed
	_session.conditions.configure(0, 0, 0)
	_session.host(_name_field.text, int(_port_field.value))


func _join() -> void:
	_apply_network_options()
	_session.join(_name_field.text, _address_field.text.strip_edges(), int(_port_field.value))


func _show_settings() -> void:
	_remember_menu_focus()
	_back_release_intent = BackRelease.NONE
	_panel.hide()
	_settings.show()
	_update_menu_background()


func _input(event: InputEvent) -> void:
	if _settings.visible:
		return
	if _keyboard != null and _keyboard.is_open():
		return
	if PadNumeric.handle(self, event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"gunplay_statistics"):
		_show_network = not _show_network
		get_viewport().set_input_as_handled()
		return
	if _session.local_id == 0:
		return
	if not (event.is_action_pressed(&"release_mouse") or event.is_action_pressed(&"pause")):
		return
	# Escape and Start toggle the menu: a pending B resume belongs to the old state.
	_back_release_intent = BackRelease.NONE
	if _panel.visible:
		_resume()
	else:
		var avatar := _session.players[_session.local_id]
		avatar.controls.set_suspended(true)
		avatar.controls.set_capture(false)
		_restore_menu()
	get_viewport().set_input_as_handled()


func _resume() -> void:
	if _session.players.has(_session.local_id):
		_remember_menu_focus()
		var controls := _session.players[_session.local_id].controls
		controls.set_suspended(false)
		controls.set_capture(true)
		_panel.hide()
		_update_menu_background()


## A on a focused text field opens the on-screen keyboard, so a pad-only player
## can enter the nickname and the address. Physical keyboard entry is untouched:
## only a gamepad-originated accept opens it, and B (or Escape) closes it first.
## B otherwise leaves the session menu: the lobby returns to the main menu, an
## active session resumes the game on the release, never on the press (B is also
## the gameplay crouch button). A focused text field consumes the first B so a
## player editing the nickname or the address never leaves by accident, and its
## release is swallowed so it cannot resume the session either.
func _unhandled_input(event: InputEvent) -> void:
	if _settings.visible or (_keyboard != null and _keyboard.is_open()):
		return
	if OnScreenKeyboard.is_gamepad_accept(event):
		var focus := get_viewport().gui_get_focus_owner()
		if focus == _name_field or focus == _address_field:
			_open_keyboard(focus as LineEdit)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"ui_cancel"):
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is LineEdit and (focus_owner as LineEdit).editable:
			_leave_text_entry(focus_owner)
			_back_release_intent = BackRelease.SWALLOW
			get_viewport().set_input_as_handled()
			return
		if not _panel.visible:
			_back_release_intent = BackRelease.NONE
			return
		# Consume before leaving so the handler never touches a detached viewport.
		get_viewport().set_input_as_handled()
		if _session.local_id == 0:
			_back_release_intent = BackRelease.NONE
			_open_solo(MAIN_MENU)
		else:
			_back_release_intent = BackRelease.RESUME
		return
	if not event.is_action_released(&"ui_cancel"):
		return
	var intent := _back_release_intent
	_back_release_intent = BackRelease.NONE
	if intent == BackRelease.NONE:
		return
	get_viewport().set_input_as_handled()
	if intent != BackRelease.RESUME or not _panel.visible:
		return
	_resume()


func _open_keyboard(field: LineEdit) -> void:
	var is_name := field == _name_field
	_keyboard.open(field, _panel,
		OnScreenKeyboard.Layout.TEXT if is_name else OnScreenKeyboard.Layout.ADDRESS,
		"Pseudo" if is_name else "Adresse IP")


func _leave_text_entry(field: Control) -> void:
	field.release_focus()
	var target: Control = _resume_button if _resume_button.visible else _join_button
	if not MenuFocus.is_focusable(target):
		target = _host_button
	if MenuFocus.is_focusable(target):
		target.grab_focus()
	else:
		MenuFocus.focus_first(_panel)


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
	_map_field.disabled = running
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
		_restore_menu()
	elif _session.message == "En jeu.":
		var local := _session.players[_session.local_id]
		if _reticle == null:
			_reticle = GunplaySpreadReticle.new()
			_reticle.weapon = local.weapon
			_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(_reticle)
		if _hud == null:
			_hud = PlayerHud.new()
			_hud.player = local.body
			_hud.map_world = local.get_parent()
			_hud.weapon = local.weapon
			_hud.duel = local.duel
			add_child(_hud)
		if local.controls.is_captured():
			_panel.hide()
	_update_menu_background()
	print("%s %s · %d joueur(s)" % [_session.role, _session.message, _session.players.size()])


func _update_menu_background() -> void:
	var menu_visible := _panel.visible and not _settings.visible
	_backdrop.visible = menu_visible and _session.local_id == 0
	_dim.visible = menu_visible and _session.local_id != 0
	if is_instance_valid(_hud):
		_hud.visible = not _panel.visible and not _settings.visible


func _process(_delta: float) -> void:
	var role := _session.role if _session.is_running() else "Menu"
	var id := str(_session.local_id) if _session.local_id != 0 else "—"
	_status.text = "%s · %s\nID %s · Joueurs %d/2" % [role, _session.message, id, _session.players.size()]
	if _session.local_id != 0:
		_status.text += "\nOpen World Lab — récolte en solo" if _session.world_lab_enabled else "\nArena PvP"
	if _session.local_id != 0:
		var names := PackedStringArray()
		for avatar in _session.players.values():
			names.append(avatar.nickname)
		_status.text += "\n%s · %s Menu" % [", ".join(names), _key(&"pause")]
	_status.text += "\n%s · Diagnostic réseau" % _key(&"gunplay_statistics")
	if _show_network:
		_show_telemetry()
	_menu_status.text = "%s · %s   /   ID %s   /   Joueurs %d/2" % [
		role, _session.message, id, _session.players.size()]
	if get_viewport().gui_get_focus_owner() in [_name_field, _address_field]:
		_menu_status.text += "   /   A · Saisir"
	_status.visible = _show_network and not _panel.visible and not _settings.visible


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
	# DEV uses one active map on the existing port. A process started with
	# --arena can still use the same release as a dedicated Arena.
	var dedicated_world := args.has("--server") and launch.channel == "dev"
	if not args.has("--arena") and (args.has("--world-lab") or dedicated_world):
		_map_field.select(1)
		_session.select_world_lab(true)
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
	print("Active map: ", "Open World Lab" if _session.world_lab_enabled else "Arena PvP")
	add_child(ServerTickMonitor.new())


func _run_probe(launch: ServerLaunchConfig) -> void:
	var probe := ServerProbe.new()
	add_child(probe)
	var healthy := await probe.run(_session.version_gate, launch.probe_address, launch.probe_port)
	get_tree().quit(0 if healthy else 1)
