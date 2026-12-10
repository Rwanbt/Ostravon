class_name PlayerHud
extends CanvasLayer

## Player-facing HUD shared by the solo labs and the duel. It reads the weapon
## and, in a duel, the authoritative health; diagnostics stay on F4.
## Every element is anchored to a screen edge so it follows any resolution.

const MARGIN: float = 32.0
const ACCENT := Color(0.55, 0.85, 1.0)
const WARNING := Color(1.0, 0.55, 0.4)
const STAMINA := Color(0.95, 0.78, 0.35)

var weapon: GunplayWeapon
var duel: ArenaDuelState
## Movement body of the local player: the endurance gauge reads its budget.
var player: FpsController

var _weapon_name: Label
var _ammo: Label
var _reload: ProgressBar
var _health: ProgressBar
var _health_label: Label
var _stamina: ProgressBar
var _stamina_label: Label
var _notice: Label


func _ready() -> void:
	layer = 5
	var weapon_box := _corner(Control.PRESET_BOTTOM_RIGHT, Vector2(-MARGIN, -MARGIN), Control.GROW_DIRECTION_BEGIN)
	weapon_box.alignment = BoxContainer.ALIGNMENT_END
	_weapon_name = _label(weapon_box, 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo = _label(weapon_box, 34, HORIZONTAL_ALIGNMENT_RIGHT)
	_reload = _bar(weapon_box, ACCENT)
	var health_box := _corner(Control.PRESET_BOTTOM_LEFT, Vector2(MARGIN, -MARGIN), Control.GROW_DIRECTION_END)
	_stamina_label = _label(health_box, 16, HORIZONTAL_ALIGNMENT_LEFT)
	_stamina = _bar(health_box, STAMINA)
	_stamina.custom_minimum_size.x = 260
	_health_label = _label(health_box, 18, HORIZONTAL_ALIGNMENT_LEFT)
	_health = _bar(health_box, Color(0.45, 0.9, 0.55))
	_health.custom_minimum_size.x = 260
	_notice = Label.new()
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_notice.position.y = 120
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_font_size_override("font_size", 24)
	_outline(_notice)
	add_child(_notice)


func _process(_delta: float) -> void:
	_present_weapon()
	_present_stamina()
	_present_duel()


func _present_weapon() -> void:
	var armed := is_instance_valid(weapon) and weapon.equipped
	_weapon_name.visible = is_instance_valid(weapon)
	_ammo.visible = armed
	_reload.visible = armed and weapon.reload_remaining > 0.0
	if not is_instance_valid(weapon):
		return
	_weapon_name.text = weapon.config.display_name if armed else "%s rangé" % weapon.config.display_name
	if not armed:
		return
	var stock := weapon.ammo_status()
	_ammo.text = stock
	_ammo.modulate = WARNING if weapon.ammo.loaded == 0 else Color.WHITE
	_reload.value = weapon.reload_progress()


## The gauge only exists where the body actually pays for its movement: a
## disabled budget means the sprint, the roll, the slide and the jump are free,
## so an always-full bar would be a lie.
func _present_stamina() -> void:
	var live := is_instance_valid(player) and player.stamina.enabled
	_stamina.visible = live
	_stamina_label.visible = live
	if not live:
		return
	var exhausted := player.stamina.is_exhausted()
	_stamina.value = player.stamina.ratio()
	_stamina.modulate = WARNING if exhausted else Color.WHITE
	_stamina_label.text = "Endurance · épuisée" if exhausted else "Endurance"
	_stamina_label.modulate = WARNING if exhausted else Color.WHITE


func _present_duel() -> void:
	var in_duel := is_instance_valid(duel)
	_health.visible = in_duel
	_health_label.visible = in_duel
	if not in_duel:
		_notice.text = ""
		return
	_health.max_value = duel.maximum_health
	_health.value = maxf(duel.health, 0.0)
	_health_label.text = "%d PV · %d élim. · %d morts" % [ceili(duel.health), duel.eliminations, duel.deaths]
	if duel.health <= 0.0:
		_notice.text = "Réapparition dans %.1f s" % duel.respawn_remaining
	elif duel.protection_remaining > 0.0:
		_notice.text = "Protection %.1f s" % duel.protection_remaining
	else:
		_notice.text = ""


func _corner(preset: Control.LayoutPreset, offset: Vector2,
		grow: Control.GrowDirection) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(preset)
	box.grow_horizontal = grow
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.position += offset
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	return box


func _label(parent: Control, size: int, alignment: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.horizontal_alignment = alignment
	_outline(label)
	parent.add_child(label)
	return label


func _bar(parent: Control, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.custom_minimum_size = Vector2(180, 6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	parent.add_child(bar)
	return bar


static func _outline(label: Label) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.06, 0.08))
