extends RefCounted

## Presentation spec for the advanced controller tuning of the Manette page.
##
## WHY a spec module and not a Control: the settings page owns the row
## primitives that register labels and readouts for its responsive layout and
## that debounce the preference writes. Rebuilding them in a child node would
## fork that ownership. This module therefore owns the UI knowledge only: the
## grouping, the French labels, the slider steps and the display units.
##
## Minimum and maximum are never copied here. `span()` reads them from
## GamepadSettings.RANGES, so the screen can neither offer a value the model
## would silently clamp nor hide a part of the range it accepts.
##
## Every row names a key that must already exist in GamepadSettings.DEFAULTS;
## `unknown_keys()` reports the reverse case instead of letting a stale label
## become a fake option the model would ignore.

const SLIDER: String = "slider"
const TOGGLE: String = "toggle"

const SECTIONS: Array[Dictionary] = [
	{
		"title": "Caméra et zooms",
		"note": "Hors visée : quand la commande de visée n’est pas active. En visée (ADS) : quand vous utilisez le viseur de l’arme. La vitesse indique la rotation à fond sur le stick droit. X règle le gauche-droite et Y le haut-bas ; × 1,00 ne change pas la vitesse du mode.",
		"rows": [
			{"key": &"look_speed_hip", "label": "Vitesse hors visée", "step": 5.0, "unit": " °/s", "decimals": 0},
			{"key": &"look_speed_ads", "label": "Vitesse en visée (ADS)", "step": 5.0, "unit": " °/s", "decimals": 0},
			{"key": &"look_scale_hip_x", "label": "Axe horizontal (X) · hors visée", "step": 0.05, "prefix": "× ", "decimals": 2},
			{"key": &"look_scale_hip_y", "label": "Axe vertical (Y) · hors visée", "step": 0.05, "prefix": "× ", "decimals": 2},
			{"key": &"look_scale_ads_x", "label": "Axe horizontal (X) · en visée (ADS)", "step": 0.05, "prefix": "× ", "decimals": 2},
			{"key": &"look_scale_ads_y", "label": "Axe vertical (Y) · en visée (ADS)", "step": 0.05, "prefix": "× ", "decimals": 2},
			{"key": &"invert_x", "label": "Inverser l’axe horizontal (X)", "kind": TOGGLE},
			{"key": &"invert_y", "label": "Inverser l’axe vertical (Y)", "kind": TOGGLE},
		],
	},
	{
		"title": "Réponse et zones mortes de la caméra",
		"note": "La zone morte interne ignore la dérive du stick droit ; la zone morte externe atteint la vitesse pleine avant la butée. La courbe plie le milieu de la course. Ces réglages s’appliquent aux deux modes, hors visée et en visée (ADS).",
		"rows": [
			{"key": &"curve", "label": "Courbe de réponse", "step": 0.05, "decimals": 2},
			{"key": &"deadzone_inner", "label": "Zone morte interne", "step": 0.02, "unit": " %", "scale": 100.0, "decimals": 0},
			{"key": &"deadzone_outer", "label": "Zone morte externe", "step": 0.02, "unit": " %", "scale": 100.0, "decimals": 0},
		],
	},
	{
		"title": "Déplacement",
		"note": "Zone morte radiale du stick gauche, indépendante de la visée. 20 % est le réglage du projet, donc les sensations actuelles ne changent pas. Le sprint au stick est désactivé par défaut : activé, pousser le stick gauche vers l’avant au-delà du seuil sprinte sans le bouton, qui reste actif.",
		"rows": [
			{"key": &"movement_deadzone", "label": "Zone morte de déplacement", "step": 0.02, "unit": " %", "scale": 100.0, "decimals": 0},
			{"key": &"sprint_stick_enabled", "label": "Sprint au stick avant", "kind": TOGGLE},
			{"key": &"sprint_stick_threshold", "label": "Seuil de sprint avant", "step": 0.05, "unit": " %", "scale": 100.0, "decimals": 0, "enabled_by": &"sprint_stick_enabled"},
		],
	},
	{
		"title": "Accélération de visée",
		"note": "Désactivée par défaut : la visée suit directement la courbe. Activée, le gain part du gain initial et rejoint la vitesse pleine pendant la durée de montée, tant que le stick reste dévié.",
		"rows": [
			{"key": &"look_acceleration_enabled", "label": "Activer l’accélération", "kind": TOGGLE},
			{"key": &"look_acceleration_floor", "label": "Gain initial", "step": 0.05, "unit": " %", "scale": 100.0, "decimals": 0, "enabled_by": &"look_acceleration_enabled"},
			{"key": &"look_acceleration_ramp", "label": "Durée de montée", "step": 0.01, "unit": " s", "decimals": 2, "enabled_by": &"look_acceleration_enabled"},
		],
	},
	{
		"title": "Boost de visée",
		"note": "Neutre à × 1,00 (valeur par défaut). Au-delà, le gain monte jusqu’au maximum après un maintien au-dessus du seuil pendant le délai, puis pendant la montée. Le boost retombe dès que le stick repasse sous le seuil ou revient au centre.",
		"rows": [
			{"key": &"look_boost_multiplier", "label": "Boost maximum", "step": 0.05, "prefix": "× ", "decimals": 2},
			{"key": &"look_boost_threshold", "label": "Seuil du boost", "step": 0.05, "unit": " %", "scale": 100.0, "decimals": 0},
			{"key": &"look_boost_delay", "label": "Délai du boost", "step": 0.01, "unit": " s", "decimals": 2},
			{"key": &"look_boost_ramp", "label": "Montée du boost", "step": 0.01, "unit": " s", "decimals": 2},
		],
	},
]


static func spec_for(key: StringName) -> Dictionary:
	for section: Dictionary in SECTIONS:
		var rows: Array = section["rows"]
		for row: Dictionary in rows:
			if row["key"] == key:
				return row
	push_warning("No tuning row describes %s." % key)
	return {}


static func is_toggle(row: Dictionary) -> bool:
	return String(row.get("kind", SLIDER)) == TOGGLE


## Slider bounds, always read from the model so the two owners cannot drift.
static func span(key: StringName) -> Vector2:
	if not GamepadSettings.RANGES.has(key):
		push_warning("Gamepad setting %s has no range." % key)
		return Vector2.ZERO
	return GamepadSettings.RANGES[key]


## Displayed value with its unit, e.g. "190 °/s", "× 1.25", "35 %", "0.25 s".
static func format(key: StringName, value: Variant) -> String:
	var row := spec_for(key)
	if row.is_empty():
		return str(value)
	var shown := float(value) * float(row.get("scale", 1.0))
	var decimals := int(row.get("decimals", 2))
	var number := ("%d" % roundi(shown)) if decimals <= 0 else String.num(shown, decimals)
	return "%s%s%s" % [String(row.get("prefix", "")), number, String(row.get("unit", ""))]


static func keys() -> Array[StringName]:
	var listed: Array[StringName] = []
	for section: Dictionary in SECTIONS:
		var rows: Array = section["rows"]
		for row: Dictionary in rows:
			listed.append(row["key"])
	return listed


## Keys this spec exposes that the model does not define: never draw those.
static func unknown_keys() -> Array[StringName]:
	var missing: Array[StringName] = []
	for key in keys():
		if not GamepadSettings.DEFAULTS.has(key):
			missing.append(key)
	return missing
