class_name PadNumeric
extends RefCounted

## Ajustement manette des champs numériques SpinBox.
##
## Un écran appelle handle() depuis son _input, avant la phase GUI, puis
## consomme l'événement quand il vaut true :
##
##     func _input(event: InputEvent) -> void:
##         if PadNumeric.handle(self, event):
##             get_viewport().set_input_as_handled()
##
## La croix gauche/droite diminue/augmente la valeur du SpinBox qui a le focus.
## L'API se base sur le focus et non sur une liste de champs : une page qui
## reconstruit ses SpinBox n'a rien à réenregistrer. Les flèches du clavier ne
## sont pas touchées, seuls les boutons manette sont traités ; haut/bas restent
## à la navigation de focus.
##
## Le pas est celui du SpinBox (step). Un écran peut le remplacer :
##
##     spin.set_meta(PadNumeric.STEP_META, 100.0)
##
## Les bornes min_value/max_value sont respectées, ainsi que allow_greater et
## allow_lesser. Un champ non éditable laisse l'événement à la navigation.

const STEP_META := &"pad_step"


## Consomme la croix gauche/droite quand un SpinBox éditable a le focus.
## true signifie que l'appelant doit marquer l'événement comme traité.
static func handle(host: Control, event: InputEvent) -> bool:
	if host == null or not is_instance_valid(host):
		return false
	if not event is InputEventJoypadButton or not (event as InputEventJoypadButton).pressed:
		return false
	var direction := 0
	if event.is_action_pressed(&"ui_right"):
		direction = 1
	elif event.is_action_pressed(&"ui_left"):
		direction = -1
	if direction == 0:
		return false
	var spin := focused_spin_box(host)
	if spin == null or not spin.editable or not spin.is_visible_in_tree():
		return false
	# Le pas est consommé même à la borne : sinon la croix ferait quitter le
	# champ dès que la valeur ne peut plus bouger.
	adjust(spin, direction)
	return true


## SpinBox dont l'éditeur interne a le focus, ou null. Godot donne le focus au
## SpinBoxLineEdit, pas au SpinBox lui-même.
static func focused_spin_box(host: Control) -> SpinBox:
	if host == null or not is_instance_valid(host) or host.get_viewport() == null:
		return null
	var focus := host.get_viewport().gui_get_focus_owner()
	if focus == null:
		return null
	if focus is SpinBox:
		return focus as SpinBox
	var parent := focus.get_parent()
	return parent as SpinBox if parent is SpinBox else null


## Applique un pas et renvoie true si la valeur a changé.
static func adjust(spin: SpinBox, direction: int) -> bool:
	if spin == null or direction == 0 or not spin.editable:
		return false
	var step := spin.step
	if spin.has_meta(STEP_META):
		step = float(spin.get_meta(STEP_META))
	if step <= 0.0:
		step = 1.0
	var previous := spin.value
	var next := previous + float(direction) * step
	if not spin.allow_lesser:
		next = maxf(next, spin.min_value)
	if not spin.allow_greater:
		next = minf(next, spin.max_value)
	if is_equal_approx(next, previous):
		return false
	spin.value = next
	return true
