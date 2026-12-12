class_name OnScreenKeyboard
extends Control

## Clavier virtuel modal pour la saisie à la manette.
##
## Une scène crée une instance et appelle open() quand la manette valide un
## champ LineEdit. Les touches sont des Button standards : la croix
## directionnelle les parcourt par la navigation de focus de Godot et A active
## la touche. B (ou Échap) annule depuis _input, avant que le menu hôte ne voie
## l'événement.
##
## Pendant l'ouverture, les contrôles de [param background] quittent le graphe
## de focus (MenuFocus.suspend_focus) : la croix directionnelle ne sort jamais
## du clavier. B annule et restaure le texte présent à l'ouverture, la touche
## « Terminer » valide et conserve la saisie. Hors clavier ouvert, le module ne
## touche à aucune entrée : la frappe du clavier physique reste celle du LineEdit.
##
## Exemple d'intégration dans un menu autonome :
##     var keyboard := OnScreenKeyboard.new()
##     keyboard.name = "OnScreenKeyboard"
##     add_child(keyboard)
##     # dans _unhandled_input :
##     var field := OnScreenKeyboard.accept_field(self, event, [_name_field])
##     if field != null:
##         keyboard.open(field, _panel, OnScreenKeyboard.Layout.TEXT, "Pseudo")
##         get_viewport().set_input_as_handled()
##
## Un onglet imbriqué (Réticules, ATH) utilise attach_to() puis open_here() :
## le clavier se monte sur l'écran qui contient l'onglet et s'affiche au-dessus
## du menu entier, sans dépendre du conteneur de l'onglet.

signal closed(field: LineEdit, confirmed: bool)

enum Layout { TEXT, ADDRESS }

const LETTER_ROWS: Array[String] = ["AZERTYUIOP", "QSDFGHJKLM", "WXCVBN"]
const DIGIT_ROW := "1234567890"
## Ponctuation des noms de profil et alphabet Base64 des codes de partage.
const SPECIAL_KEYS: Array[String] = [".", ":", "-", "_", "/", "+", "=", "'", ",", "@"]
const SPACE_KEY := "Espace"
const BACKSPACE_KEY := "Effacer"
const SHIFT_KEY := "Maj"
const CONFIRM_KEY := "Terminer"
const CANCEL_KEY := "Annuler"
const TITLE_TEXT := "SAISIE AU CLAVIER"
const HINT_TEXT := "Croix directionnelle : choisir   ·   A : valider   ·   Maj : casse   ·   B ou Échap : annuler"
const BACKDROP_COLOR := Color("050708b3")
const PANEL_MIN_WIDTH := 540.0
const KEY_MIN_SIZE := Vector2(44.0, 38.0)
const ROW_SEPARATION := 6
const EDGE_MARGIN := 24
const MODAL_LAYER := 20

## Champ visé pendant l'ouverture ; null hors saisie.
var target_field: LineEdit

var _open := false
var _title := ""
var _original_text := ""
var _background: Node
var _modal_scope: Control
var _suspended_focus: Dictionary[Control, int] = {}
var _rows: VBoxContainer
var _preview: Label
var _letter_rows: Array[HBoxContainer] = []
var _letter_keys: Array[Button] = []
var _digit_row: HBoxContainer
var _special_row: HBoxContainer
var _action_row: HBoxContainer
var _shift_key: Button


func _ready() -> void:
	MenuFocus.install_gamepad_ui_actions()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = MODAL_LAYER
	_build()
	hide()


## Annulation au tout début du pipeline d'entrée : le menu hôte peut fermer sur
## Échap depuis son propre _input, donc le clavier doit consommer B/Échap avant
## lui. Les nœuds reçoivent _input dans l'ordre inverse de l'arbre, et le clavier
## est monté après le menu.
func _input(event: InputEvent) -> void:
	if not _open or not MenuFocus.is_back_event(event):
		return
	get_viewport().set_input_as_handled()
	close(false)


## Vrai pour l'appui manette qui ouvre la saisie. Le clavier physique garde son
## propre chemin (Entrée reste géré par le LineEdit) : la touche A n'ouvre le
## clavier que si elle vient d'une manette.
static func is_gamepad_accept(event: InputEvent) -> bool:
	if not event is InputEventJoypadButton:
		return false
	return event.is_action_pressed(&"ui_accept")


## Le champ éditable parmi [param fields] que l'appui manette doit ouvrir, ou
## null. L'écran garde la liste de ses champs : une touche A sur un bouton ne
## déclenche jamais la saisie.
static func accept_field(host: Control, event: InputEvent, fields: Array) -> LineEdit:
	if host == null or not is_instance_valid(host) or not is_gamepad_accept(event):
		return null
	var focus := host.get_viewport().gui_get_focus_owner()
	if focus == null or not fields.has(focus):
		return null
	var field := focus as LineEdit
	if field == null or not field.editable or not field.is_visible_in_tree():
		return null
	return field


## Contrôle le plus externe qui contient [param scope] : l'écran qui porte le
## menu. La remontée s'arrête sur un parent non-Control (Window, CanvasLayer).
static func screen_root(scope: Node) -> Control:
	var node := scope
	while node != null and node.get_parent() is Control:
		node = node.get_parent()
	return node as Control


## Monte le clavier sur l'écran qui contient [param scope], pour qu'un onglet
## imbriqué affiche quand même le modal au-dessus du menu entier. L'écran
## devient aussi le fond suspendu par open_here().
func attach_to(scope: Node) -> void:
	var host := screen_root(scope)
	if host == null or host == self:
		return
	_modal_scope = host
	if get_parent() == host:
		return
	if _open:
		close(false)
	if get_parent() != null:
		get_parent().remove_child(self)
	host.add_child(self)


## Ouvre le clavier contre l'écran mémorisé par attach_to(), le cas courant
## d'un onglet de réglages.
func open_here(field: LineEdit, layout: Layout = Layout.TEXT, title: String = "") -> void:
	open(field, _modal_scope, layout, title)


## Ouvre le clavier modal pour [param field]. [param background] est le sous-arbre
## dont les contrôles quittent le graphe de focus pendant la saisie, [param layout]
## ordonne les touches et choisit la touche initiale, [param title] nomme le champ
## dans l'aperçu. Sans [param background], l'écran mémorisé par attach_to() sert
## de fond.
func open(field: LineEdit, background: Node = null, layout: Layout = Layout.TEXT,
		title: String = "") -> void:
	if field == null or not is_instance_valid(field) or not field.editable \
			or not field.is_visible_in_tree():
		return
	if _open:
		close(false)
	target_field = field
	_original_text = field.text
	_title = title if not title.is_empty() else String(field.name)
	var scope := background if is_instance_valid(background) else _modal_scope
	_background = scope if is_instance_valid(scope) else null
	if _background != null:
		_suspended_focus = MenuFocus.suspend_focus(_background, self)
	_order_rows(layout)
	_prepare_field(field)
	_set_lowercase(false)
	_update_preview()
	show()
	_open = true
	_focus_first_key(layout)


## Ferme le clavier. [param confirmed] conserve la saisie ; sinon le texte
## d'origine est restauré. Le focus retourne au champ dans les deux cas.
func close(confirmed: bool = false) -> void:
	if not _open:
		return
	_open = false
	var field := target_field
	target_field = null
	if is_instance_valid(field) and not confirmed:
		field.text = _original_text
	MenuFocus.restore_focus_modes(_suspended_focus)
	_suspended_focus.clear()
	hide()
	_background = null
	if not is_instance_valid(field):
		return
	field.grab_focus()
	field.caret_column = field.text.length()
	field.deselect()
	closed.emit(field, confirmed)


func is_open() -> bool:
	return _open


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP_COLOR
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_STOP
	for side in [&"margin_left", &"margin_top", &"margin_right", &"margin_bottom"]:
		margin.add_theme_constant_override(side, EDGE_MARGIN)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_END
	margin.add_child(column)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"MenuPanel"
	panel.custom_minimum_size.x = PANEL_MIN_WIDTH
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override(&"separation", 10)
	panel.add_child(content)
	var title := Label.new()
	title.text = TITLE_TEXT
	title.theme_type_variation = &"AccentLabel"
	content.add_child(title)
	_preview = Label.new()
	_preview.theme_type_variation = &"DataLabel"
	_preview.clip_text = true
	content.add_child(_preview)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override(&"separation", ROW_SEPARATION)
	content.add_child(_rows)
	_build_keys()
	var hint := Label.new()
	hint.text = HINT_TEXT
	hint.theme_type_variation = &"MutedLabel"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(hint)


func _build_keys() -> void:
	for row_text in LETTER_ROWS:
		var row := _new_row()
		_letter_rows.append(row)
		for character in _characters(row_text):
			_letter_keys.append(_add_key(row, character))
	_digit_row = _new_row()
	for digit in _characters(DIGIT_ROW):
		_add_key(_digit_row, digit)
	_special_row = _new_row()
	for symbol in SPECIAL_KEYS:
		_add_key(_special_row, symbol)
	_action_row = _new_row()
	_add_key(_action_row, SPACE_KEY)
	_add_key(_action_row, BACKSPACE_KEY)
	_shift_key = _add_key(_action_row, SHIFT_KEY)
	_shift_key.toggle_mode = true
	_add_key(_action_row, CONFIRM_KEY, &"PrimaryButton")
	_add_key(_action_row, CANCEL_KEY, &"GhostButton")


func _new_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", ROW_SEPARATION)
	_rows.add_child(row)
	return row


func _add_key(parent: HBoxContainer, key_text: String,
		variation: StringName = &"") -> Button:
	var key := Button.new()
	key.text = key_text
	if not variation.is_empty():
		key.theme_type_variation = variation
	key.custom_minimum_size = KEY_MIN_SIZE
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key.focus_mode = Control.FOCUS_ALL
	key.pressed.connect(_activate.bind(key))
	parent.add_child(key)
	return key


## La disposition choisit l'ordre des rangées, pas leur contenu : la saisie
## d'adresse met les chiffres et la ponctuation en tête, le pseudo les lettres.
func _order_rows(layout: Layout) -> void:
	var order: Array[Node] = []
	if layout == Layout.ADDRESS:
		order.append(_digit_row)
		order.append(_special_row)
		for row in _letter_rows:
			order.append(row)
	else:
		for row in _letter_rows:
			order.append(row)
		order.append(_digit_row)
		order.append(_special_row)
	order.append(_action_row)
	for index in order.size():
		_rows.move_child(order[index], index)


func _focus_first_key(layout: Layout) -> void:
	var row := _digit_row if layout == Layout.ADDRESS else _letter_rows[0]
	var key := row.get_child(0) as Button
	if key != null:
		key.grab_focus()


func _activate(key: Button) -> void:
	if key == _shift_key:
		_set_lowercase(key.button_pressed)
		return
	var key_text := key.text
	if key_text == CONFIRM_KEY:
		close(true)
		return
	if key_text == CANCEL_KEY:
		close(false)
		return
	if key_text == BACKSPACE_KEY:
		_backspace()
	elif key_text == SPACE_KEY:
		_insert(" ")
	else:
		_insert(key_text)
	_update_preview()


## Maj bascule la casse des lettres sans toucher aux autres touches : un nom de
## profil ou un code de partage Base64 peut ainsi être saisi tel quel. Le clavier
## démarre en majuscules, la touche allumée signale le mode minuscules.
func _set_lowercase(value: bool) -> void:
	if _shift_key != null:
		_shift_key.set_pressed_no_signal(value)
	for letter_key in _letter_keys:
		letter_key.text = letter_key.text.to_lower() if value else letter_key.text.to_upper()


func _insert(value: String) -> void:
	if not is_instance_valid(target_field):
		return
	_delete_selection(target_field)
	target_field.insert_text_at_caret(value)


func _backspace() -> void:
	if not is_instance_valid(target_field):
		return
	if target_field.has_selection():
		_delete_selection(target_field)
	elif target_field.caret_column > 0:
		target_field.delete_char_at_caret()


## Même contrat que le clavier physique : une sélection est remplacée par la
## frappe suivante et Effacer la supprime en premier.
static func _delete_selection(field: LineEdit) -> void:
	if not field.has_selection():
		return
	var from := field.get_selection_from_column()
	var to := field.get_selection_to_column()
	field.delete_text(from, to)
	field.caret_column = from


## La saisie manette s'ajoute après le texte existant : le curseur revient à la
## fin et aucune sélection ne reste active pendant que le clavier a le focus.
static func _prepare_field(field: LineEdit) -> void:
	field.deselect()
	field.caret_column = field.text.length()


func _update_preview() -> void:
	if not is_instance_valid(target_field):
		return
	var text := target_field.text
	if target_field.max_length > 0:
		_preview.text = "%s : %s   (%d/%d)" % [
			_title, text, text.length(), target_field.max_length]
	else:
		_preview.text = "%s : %s" % [_title, text]


static func _characters(text: String) -> Array[String]:
	var characters: Array[String] = []
	for position in text.length():
		characters.append(text[position])
	return characters
