class_name GamepadGlyphs
extends RefCounted

## Textures de glyphes de manette pour les interfaces du prototype.
##
## Le module ne dépend d'aucun asset importé : chaque glyphe est un SVG minimal
## original, rasterisé à la demande par Image.load_svg_from_string puis mis en
## cache par famille et par taille. Aucun singleton, aucun autoload.
##
## Familles : Xbox (lettres A/B/X/Y, LB/RB, LT/RT) et PlayStation (croix, rond,
## carré, triangle, L1/R1, L2/R2). La famille se déduit du nom et du GUID
## renvoyés par Input.get_joy_name()/get_joy_guid(), ou se force avec
## select_family(). Sans détection, les visuels Xbox servent de repli et les
## textes d'accessibilité décrivent la position neutre.
##
## Exemple :
##     var glyphs := GamepadGlyphs.new()                         # détection auto
##     glyphs.follow_device(event.device)                        # manette active
##     glyphs.select_family(GamepadGlyphs.Family.PLAYSTATION)    # choix explicite
##     button.icon = glyphs.texture_for_button(JOY_BUTTON_A)
##     button.accessibility_name = glyphs.accessibility_text_for_button(JOY_BUTTON_A)
##     trigger.texture = glyphs.texture_for_axis(JOY_AXIS_TRIGGER_LEFT)
##     prompt.texture = glyphs.texture_for_motion(JOY_AXIS_LEFT_X, -1.0)
##
## Les textures sont mises en cache par instance ; réutiliser la même instance
## pour une interface donnée. Les textes d'accessibilité sont en français, comme
## le reste de l'interface du prototype. Si le build Godot n'expose pas le
## module SVG, les textures valent null : conserver alors le texte d'invite.

enum Family { UNKNOWN = 0, XBOX = 1, PLAYSTATION = 2 }

const DEFAULT_TEXTURE_SIZE: int = 32
const MIN_TEXTURE_SIZE: int = 8
const MAX_TEXTURE_SIZE: int = 128
const VIEWBOX_SIZE: float = 64.0

const MICROSOFT_VENDOR: int = 0x045E
const SONY_VENDOR: int = 0x054C

const XBOX_NAME_TOKENS: PackedStringArray = ["xbox", "xinput", "x-box", "microsoft"]
const PLAYSTATION_NAME_TOKENS: PackedStringArray = [
	"playstation", "dualshock", "dualsense", "sony", "ps3", "ps4", "ps5",
]

## Famille utilisée pour les visuels et les textes. UNKNOWN replie les visuels
## sur Xbox et les textes sur une description neutre de la position.
var family: Family = Family.UNKNOWN

var _cache: Dictionary[String, Texture2D] = {}


func _init(device: int = -1) -> void:
	follow_device(device)


# --- Détection de famille ----------------------------------------------------

## Déduit la famille d'après le nom et le GUID rapportés par Godot. Le GUID est
## prioritaire : il porte l'identifiant de fournisseur USB, stable d'une locale
## à l'autre. Le nom couvre les pilotes qui ne renseignent pas le GUID.
static func detect_family(joy_name: String, joy_guid: String = "") -> Family:
	match _guid_vendor(joy_guid):
		MICROSOFT_VENDOR:
			return Family.XBOX
		SONY_VENDOR:
			return Family.PLAYSTATION
	var normalized_name := joy_name.to_lower()
	for token in XBOX_NAME_TOKENS:
		if normalized_name.contains(token):
			return Family.XBOX
	for token in PLAYSTATION_NAME_TOKENS:
		if normalized_name.contains(token):
			return Family.PLAYSTATION
	return Family.UNKNOWN


## Famille de la manette connectée demandée, ou de la première manette si
## device < 0. Renvoie UNKNOWN quand aucune manette n'est disponible.
static func detect_device_family(device: int = -1) -> Family:
	var target := device
	if target < 0:
		var connected := Input.get_connected_joypads()
		if connected.is_empty():
			return Family.UNKNOWN
		target = connected[0]
	return detect_family(Input.get_joy_name(target), Input.get_joy_guid(target))


## Détecte et applique la famille de la manette demandée.
func follow_device(device: int = -1) -> Family:
	select_family(detect_device_family(device))
	return family


## Applique une famille explicitement, par exemple depuis un réglage joueur.
## UNKNOWN est accepté : il sert de repli neutre.
func select_family(value: Family) -> void:
	if value == family:
		return
	family = value
	_cache.clear()


# --- Textures ----------------------------------------------------------------

## Texture du bouton demandé, ou null si aucun glyphe n'existe pour ce bouton.
## size est la taille d'affichage souhaitée en pixels, bornée pour éviter les
## rasterisations abusives.
func texture_for_button(button: JoyButton, size: int = DEFAULT_TEXTURE_SIZE) -> Texture2D:
	var body := _button_body(int(button))
	if body.is_empty():
		return null
	return _render(body, size, "button/%d/%d" % [int(_family_visual()), int(button)])


## Texture d'un axe sans direction : gâchette, ou stick au repos. Pour un stick
## incliné, utiliser texture_for_motion() afin de choisir la flèche.
func texture_for_axis(axis: JoyAxis, size: int = DEFAULT_TEXTURE_SIZE) -> Texture2D:
	return texture_for_motion(axis, 0.0, size)


## Texture d'un mouvement de stick ou de gâchette. Pour un stick, le signe de
## direction choisit la flèche (X : négatif = gauche ; Y : négatif = haut). Pour
## une gâchette, la direction est ignorée.
func texture_for_motion(axis: JoyAxis, direction: float = 0.0,
		size: int = DEFAULT_TEXTURE_SIZE) -> Texture2D:
	var body := _motion_body(axis, direction)
	if body.is_empty():
		return null
	var axis_id := int(axis)
	var bucket := _direction_bucket(axis, direction)
	return _render(body, size, "motion/%d/%d/%d" % [int(_family_visual()), axis_id, bucket])


## Texture correspondant à un événement manette, pour les invites de commandes.
func texture_for_event(event: InputEvent, size: int = DEFAULT_TEXTURE_SIZE) -> Texture2D:
	if event is InputEventJoypadButton:
		return texture_for_button(event.button_index, size)
	if event is InputEventJoypadMotion:
		return texture_for_motion(event.axis, event.axis_value, size)
	return null


# --- Accessibilité -----------------------------------------------------------

## Texte à exposer via Control.accessibility_name (ou un tooltip) pour le
## bouton demandé. Renvoie toujours une chaîne, même pour un bouton inconnu.
func accessibility_text_for_button(button: JoyButton) -> String:
	var texts := _button_texts()
	return texts.get(int(button), "Bouton de manette %d" % int(button))


## Texte d'accessibilité d'un axe, sans direction : utile pour les gâchettes et
## pour décrire un stick indépendamment de son inclinaison.
func accessibility_text_for_axis(axis: JoyAxis) -> String:
	var texts := _axis_texts()
	return texts.get(int(axis), "Axe de manette %d" % int(axis))


## Texte directionnel d'un mouvement de stick, ou texte d'axe pour une
## gâchette. direction suit la convention de Godot (négatif = haut/gauche).
func accessibility_text_for_motion(axis: JoyAxis, direction: float = 0.0) -> String:
	var axis_id := int(axis)
	if axis_id not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y] \
			or is_zero_approx(direction):
		return accessibility_text_for_axis(axis)
	return "%s %s" % [_stick_text(axis), _direction_text(axis, direction)]


## Texte d'accessibilité d'un événement manette, vide pour les autres entrées.
func accessibility_text_for_event(event: InputEvent) -> String:
	if event is InputEventJoypadButton:
		return accessibility_text_for_button(event.button_index)
	if event is InputEventJoypadMotion:
		return accessibility_text_for_motion(event.axis, event.axis_value)
	return ""


# --- Construction des SVG ----------------------------------------------------

func _family_visual() -> Family:
	return Family.PLAYSTATION if family == Family.PLAYSTATION else Family.XBOX


func _render(body: String, size: int, key: String) -> Texture2D:
	var clamped := clampi(size, MIN_TEXTURE_SIZE, MAX_TEXTURE_SIZE)
	var cache_key := "%s/%d" % [key, clamped]
	if _cache.has(cache_key):
		return _cache[cache_key]
	var image := Image.new()
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">%s</svg>' % body
	var error := image.load_svg_from_string(svg, float(clamped) / VIEWBOX_SIZE)
	if error != OK:
		push_warning("GamepadGlyphs: SVG rasterization failed (%s, error %d)." % [cache_key, error])
		return null
	var texture := ImageTexture.create_from_image(image)
	_cache[cache_key] = texture
	return texture


func _button_body(button: int) -> String:
	var visual := _family_visual()
	match button:
		JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y:
			var faces := _PLAYSTATION_FACE if visual == Family.PLAYSTATION else _XBOX_FACE
			return faces.get(button, "")
		JOY_BUTTON_BACK:
			return _BACK_BODY
		JOY_BUTTON_GUIDE:
			return _GUIDE_BODY
		JOY_BUTTON_START:
			return _START_BODY
		JOY_BUTTON_LEFT_STICK:
			return _stick_click_body("left")
		JOY_BUTTON_RIGHT_STICK:
			return _stick_click_body("right")
		JOY_BUTTON_LEFT_SHOULDER:
			return _shoulder_body("left", visual)
		JOY_BUTTON_RIGHT_SHOULDER:
			return _shoulder_body("right", visual)
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			return _DPAD_SHAPE + _DPAD_ARROWS.get(button, "")
		JOY_BUTTON_TOUCHPAD:
			return _TOUCHPAD_BODY
	return ""


func _motion_body(axis: JoyAxis, direction: float) -> String:
	match int(axis):
		JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y:
			return _stick_motion_body("left", int(axis), direction)
		JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y:
			return _stick_motion_body("right", int(axis), direction)
		JOY_AXIS_TRIGGER_LEFT:
			return _trigger_body("left", _family_visual())
		JOY_AXIS_TRIGGER_RIGHT:
			return _trigger_body("right", _family_visual())
	return ""


func _direction_bucket(axis: JoyAxis, direction: float) -> int:
	if int(axis) in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] or is_zero_approx(direction):
		return 0
	return 1 if direction > 0.0 else -1


func _stick_motion_body(side: String, axis: int, direction: float) -> String:
	var letter := _STICK_LETTER_L if side == "left" else _STICK_LETTER_R
	var arrow := ""
	if not is_zero_approx(direction):
		var horizontal := axis == JOY_AXIS_LEFT_X or axis == JOY_AXIS_RIGHT_X
		if horizontal:
			arrow = _ARROW_LEFT if direction < 0.0 else _ARROW_RIGHT
		else:
			arrow = _ARROW_UP if direction < 0.0 else _ARROW_DOWN
	return _STICK_SHAPE + '<path d="%s" %s/>' % [letter, _SYMBOL_STYLE] + arrow


func _stick_click_body(side: String) -> String:
	var letter := _STICK_CLICK_L if side == "left" else _STICK_CLICK_R
	return _STICK_CLICK_SHAPE + '<path d="%s" %s/>' % [letter, _STICK_CLICK_STYLE]


func _shoulder_body(side: String, visual: Family) -> String:
	var letter := _LETTER_L if side == "left" else _LETTER_R
	var mark := _MARK_B if visual == Family.XBOX else _MARK_1
	return _SHOULDER_SHAPE + _two_marks(letter, mark, _MARK_STYLE)


func _trigger_body(side: String, visual: Family) -> String:
	var letter := _TRIGGER_LETTER_L if side == "left" else _TRIGGER_LETTER_R
	var mark := _TRIGGER_MARK_T if visual == Family.XBOX else _TRIGGER_MARK_2
	return _TRIGGER_SHAPE + _two_marks(letter, mark, _TRIGGER_MARK_STYLE)


func _two_marks(first: String, second: String, style: String) -> String:
	return '<path d="%s" %s/><path d="%s" %s/>' % [first, style, second, style]


# --- Textes d'accessibilité --------------------------------------------------

func _button_texts() -> Dictionary[int, String]:
	match family:
		Family.PLAYSTATION:
			return _PLAYSTATION_BUTTON_TEXTS
		Family.XBOX:
			return _XBOX_BUTTON_TEXTS
	return _UNKNOWN_BUTTON_TEXTS


func _axis_texts() -> Dictionary[int, String]:
	match family:
		Family.PLAYSTATION:
			return _PLAYSTATION_AXIS_TEXTS
		Family.XBOX:
			return _XBOX_AXIS_TEXTS
	return _UNKNOWN_AXIS_TEXTS


static func _stick_text(axis: JoyAxis) -> String:
	return "Stick gauche" if int(axis) in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] else "Stick droit"


static func _direction_text(axis: JoyAxis, direction: float) -> String:
	if int(axis) in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X]:
		return "vers la gauche" if direction < 0.0 else "vers la droite"
	return "vers le haut" if direction < 0.0 else "vers le bas"


## Extrait l'identifiant de fournisseur du GUID SDL rendu par Godot
## (octets 4-5, little-endian). Renvoie 0 quand le GUID est inexploitable.
static func _guid_vendor(joy_guid: String) -> int:
	var hex := ""
	for character in joy_guid.to_lower():
		if character in "0123456789abcdef":
			hex += character
	if hex.length() < 12:
		return 0
	return hex.substr(8, 2).hex_to_int() | (hex.substr(10, 2).hex_to_int() << 8)


# --- Art original ------------------------------------------------------------

const _XBOX_FACE: Dictionary[int, String] = {
	JOY_BUTTON_A: '<circle cx="32" cy="32" r="27" fill="#107C10"/><path d="M20 48L32 14L44 48M25 37H39" fill="none" stroke="#D6D2C4" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>',
	JOY_BUTTON_B: '<circle cx="32" cy="32" r="27" fill="#C42B1C"/><path d="M23 16V48M23 16H34Q43 16 43 25Q43 32 34 32H23M23 32H35Q45 32 45 40Q45 48 35 48H23" fill="none" stroke="#D6D2C4" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>',
	JOY_BUTTON_X: '<circle cx="32" cy="32" r="27" fill="#0A5CD8"/><path d="M20 16L44 48M44 16L20 48" fill="none" stroke="#D6D2C4" stroke-width="5" stroke-linecap="round"/>',
	JOY_BUTTON_Y: '<circle cx="32" cy="32" r="27" fill="#F2B90D"/><path d="M20 15L32 32L44 15M32 32V49" fill="none" stroke="#111417" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>',
}

const _PLAYSTATION_FACE: Dictionary[int, String] = {
	JOY_BUTTON_A: '<circle cx="32" cy="32" r="28" fill="#252B2E" stroke="#929DA2" stroke-width="2"/><path d="M18 18L46 46M46 18L18 46" fill="none" stroke="#D6D2C4" stroke-width="5" stroke-linecap="round"/>',
	JOY_BUTTON_B: '<circle cx="32" cy="32" r="28" fill="#252B2E" stroke="#929DA2" stroke-width="2"/><circle cx="32" cy="32" r="16" fill="none" stroke="#D6D2C4" stroke-width="5"/>',
	JOY_BUTTON_X: '<circle cx="32" cy="32" r="28" fill="#252B2E" stroke="#929DA2" stroke-width="2"/><rect x="17" y="17" width="30" height="30" rx="2" fill="none" stroke="#D6D2C4" stroke-width="5"/>',
	JOY_BUTTON_Y: '<circle cx="32" cy="32" r="28" fill="#252B2E" stroke="#929DA2" stroke-width="2"/><path d="M32 14L50 46H14Z" fill="none" stroke="#D6D2C4" stroke-width="5" stroke-linejoin="round"/>',
}

const _BACK_BODY := '<g fill="#111417" fill-opacity="0.72" stroke="#929DA2" stroke-width="2" stroke-linejoin="round"><rect x="14" y="20" width="24" height="26" rx="4"/><rect x="26" y="14" width="24" height="26" rx="4"/></g><path d="M20 30H32M20 36H28" fill="none" stroke="#D6D2C4" stroke-width="2.4" stroke-linecap="round"/>'

const _START_BODY := '<rect x="12" y="17" width="40" height="30" rx="7" fill="#111417" fill-opacity="0.72" stroke="#929DA2" stroke-width="2"/><path d="M21 26H43M21 32H43M21 38H43" fill="none" stroke="#D6D2C4" stroke-width="3" stroke-linecap="round"/>'

const _GUIDE_BODY := '<rect x="11" y="11" width="42" height="42" rx="11" fill="#111417" fill-opacity="0.72" stroke="#929DA2" stroke-width="2"/><path d="M19 32L32 18L45 32M23 29V46H41V29M28 46V37H36V46" fill="none" stroke="#D6D2C4" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>'

const _TOUCHPAD_BODY := '<rect x="7" y="20" width="50" height="24" rx="5" fill="#111417" fill-opacity="0.72" stroke="#929DA2" stroke-width="2"/><circle cx="32" cy="33" r="4.5" fill="none" stroke="#D6D2C4" stroke-width="2"/><path d="M32 20V15" fill="none" stroke="#D6D2C4" stroke-width="2" stroke-linecap="round"/>'

const _DPAD_SHAPE := '<path d="M25 8H39V25H56V39H39V56H25V39H8V25H25Z" fill="#111417" fill-opacity="0.72" stroke="#929DA2" stroke-width="2" stroke-linejoin="round"/>'

const _DPAD_ARROWS: Dictionary[int, String] = {
	JOY_BUTTON_DPAD_UP: '<path d="M32 12L39 23H25Z" fill="#D6D2C4"/>',
	JOY_BUTTON_DPAD_DOWN: '<path d="M32 52L25 41H39Z" fill="#D6D2C4"/>',
	JOY_BUTTON_DPAD_LEFT: '<path d="M12 32L23 25V39Z" fill="#D6D2C4"/>',
	JOY_BUTTON_DPAD_RIGHT: '<path d="M52 32L41 25V39Z" fill="#D6D2C4"/>',
}

const _STICK_SHAPE := '<circle cx="32" cy="32" r="23" fill="#111417" fill-opacity="0.72" stroke="#929DA2" stroke-width="2"/><circle cx="32" cy="32" r="10" fill="#252B2E" stroke="#D6D2C4" stroke-width="2"/>'

const _STICK_CLICK_SHAPE := '<circle cx="32" cy="32" r="23" fill="#111417" fill-opacity="0.72" stroke="#929DA2" stroke-width="2"/><circle cx="32" cy="32" r="13" fill="#252B2E" stroke="#D6D2C4" stroke-width="2"/>'

const _SHOULDER_SHAPE := '<rect x="6" y="21" width="52" height="22" rx="11" fill="#111417" fill-opacity="0.72" stroke="#929DA2" stroke-width="2"/><path d="M12 24.5H52" fill="none" stroke="#929DA2" stroke-width="1.2" stroke-linecap="round" opacity="0.55"/>'

const _TRIGGER_SHAPE := '<path d="M20 10H44L49 28Q51 47 32 54Q13 47 15 28Z" fill="#111417" fill-opacity="0.72" stroke="#929DA2" stroke-width="2" stroke-linejoin="round"/><path d="M22 20Q32 15 42 20" fill="none" stroke="#929DA2" stroke-width="1.4" stroke-linecap="round" opacity="0.55"/><path d="M28 45L32 49L36 45" fill="none" stroke="#D6D2C4" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'

const _SYMBOL_STYLE := 'fill="none" stroke="#D6D2C4" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"'
const _MARK_STYLE := 'fill="none" stroke="#D6D2C4" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"'
const _TRIGGER_MARK_STYLE := 'fill="none" stroke="#D6D2C4" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"'
const _STICK_CLICK_STYLE := 'fill="none" stroke="#D6D2C4" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"'

const _LETTER_L := "M18 26V38H26"
const _LETTER_R := "M16 38V26H22Q27 26 27 31Q27 36 22 36H16M22 36L27 38"

const _MARK_B := "M33 26V38M33 26H37Q41 26 41 29Q41 32 37 32H33M33 32H37Q41 32 41 35Q41 38 37 38H33"
const _MARK_1 := "M36 26L38 24V38"

const _TRIGGER_LETTER_L := "M20 29V41H27"
const _TRIGGER_LETTER_R := "M18 41V29H24Q29 29 29 34Q29 39 24 39H18M24 39L29 41"
const _TRIGGER_MARK_T := "M34 29H42M38 29V41"
const _TRIGGER_MARK_2 := "M34 32Q34 29 38 29Q42 29 42 32Q42 34 38 37L34 41H42"

const _STICK_LETTER_L := "M28 27V37H35"
const _STICK_LETTER_R := "M26 37V27H31Q35 27 35 31.5Q35 37 31 37H26M31 37L35 38"

const _STICK_CLICK_L := "M25 26V38H33"
const _STICK_CLICK_R := "M23 38V26H29Q34 26 34 32Q34 38 29 38H23M28.5 38L34 39"

const _ARROW_LEFT := '<path d="M21 32H12M17 27L12 32L17 37" fill="none" stroke="#D6D2C4" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>'
const _ARROW_RIGHT := '<path d="M43 32H52M47 27L52 32L47 37" fill="none" stroke="#D6D2C4" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>'
const _ARROW_UP := '<path d="M32 21V12M27 17L32 12L37 17" fill="none" stroke="#D6D2C4" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>'
const _ARROW_DOWN := '<path d="M32 43V52M27 47L32 52L37 47" fill="none" stroke="#D6D2C4" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>'

# --- Dictionnaires de textes -------------------------------------------------

const _XBOX_BUTTON_TEXTS: Dictionary[int, String] = {
	JOY_BUTTON_A: "Bouton A",
	JOY_BUTTON_B: "Bouton B",
	JOY_BUTTON_X: "Bouton X",
	JOY_BUTTON_Y: "Bouton Y",
	JOY_BUTTON_BACK: "Bouton Vue",
	JOY_BUTTON_GUIDE: "Bouton Guide",
	JOY_BUTTON_START: "Bouton Menu",
	JOY_BUTTON_LEFT_STICK: "Clic stick gauche (L3)",
	JOY_BUTTON_RIGHT_STICK: "Clic stick droit (R3)",
	JOY_BUTTON_LEFT_SHOULDER: "Bouton d'épaule gauche (LB)",
	JOY_BUTTON_RIGHT_SHOULDER: "Bouton d'épaule droit (RB)",
	JOY_BUTTON_DPAD_UP: "Croix directionnelle haut",
	JOY_BUTTON_DPAD_DOWN: "Croix directionnelle bas",
	JOY_BUTTON_DPAD_LEFT: "Croix directionnelle gauche",
	JOY_BUTTON_DPAD_RIGHT: "Croix directionnelle droite",
	JOY_BUTTON_TOUCHPAD: "Pavé tactile",
}

const _PLAYSTATION_BUTTON_TEXTS: Dictionary[int, String] = {
	JOY_BUTTON_A: "Bouton croix",
	JOY_BUTTON_B: "Bouton rond",
	JOY_BUTTON_X: "Bouton carré",
	JOY_BUTTON_Y: "Bouton triangle",
	JOY_BUTTON_BACK: "Bouton Création",
	JOY_BUTTON_GUIDE: "Bouton PS",
	JOY_BUTTON_START: "Bouton Options",
	JOY_BUTTON_LEFT_STICK: "Clic stick gauche (L3)",
	JOY_BUTTON_RIGHT_STICK: "Clic stick droit (R3)",
	JOY_BUTTON_LEFT_SHOULDER: "Bouton d'épaule gauche (L1)",
	JOY_BUTTON_RIGHT_SHOULDER: "Bouton d'épaule droit (R1)",
	JOY_BUTTON_DPAD_UP: "Croix directionnelle haut",
	JOY_BUTTON_DPAD_DOWN: "Croix directionnelle bas",
	JOY_BUTTON_DPAD_LEFT: "Croix directionnelle gauche",
	JOY_BUTTON_DPAD_RIGHT: "Croix directionnelle droite",
	JOY_BUTTON_TOUCHPAD: "Pavé tactile",
}

const _UNKNOWN_BUTTON_TEXTS: Dictionary[int, String] = {
	JOY_BUTTON_A: "Bouton bas (A ou croix)",
	JOY_BUTTON_B: "Bouton droit (B ou rond)",
	JOY_BUTTON_X: "Bouton gauche (X ou carré)",
	JOY_BUTTON_Y: "Bouton haut (Y ou triangle)",
	JOY_BUTTON_BACK: "Bouton retour",
	JOY_BUTTON_GUIDE: "Bouton Guide",
	JOY_BUTTON_START: "Bouton start",
	JOY_BUTTON_LEFT_STICK: "Clic stick gauche (L3)",
	JOY_BUTTON_RIGHT_STICK: "Clic stick droit (R3)",
	JOY_BUTTON_LEFT_SHOULDER: "Bouton d'épaule gauche",
	JOY_BUTTON_RIGHT_SHOULDER: "Bouton d'épaule droit",
	JOY_BUTTON_DPAD_UP: "Croix directionnelle haut",
	JOY_BUTTON_DPAD_DOWN: "Croix directionnelle bas",
	JOY_BUTTON_DPAD_LEFT: "Croix directionnelle gauche",
	JOY_BUTTON_DPAD_RIGHT: "Croix directionnelle droite",
	JOY_BUTTON_TOUCHPAD: "Pavé tactile",
}

const _XBOX_AXIS_TEXTS: Dictionary[int, String] = {
	JOY_AXIS_LEFT_X: "Stick gauche, axe horizontal",
	JOY_AXIS_LEFT_Y: "Stick gauche, axe vertical",
	JOY_AXIS_RIGHT_X: "Stick droit, axe horizontal",
	JOY_AXIS_RIGHT_Y: "Stick droit, axe vertical",
	JOY_AXIS_TRIGGER_LEFT: "Gâchette gauche (LT)",
	JOY_AXIS_TRIGGER_RIGHT: "Gâchette droite (RT)",
}

const _PLAYSTATION_AXIS_TEXTS: Dictionary[int, String] = {
	JOY_AXIS_LEFT_X: "Stick gauche, axe horizontal",
	JOY_AXIS_LEFT_Y: "Stick gauche, axe vertical",
	JOY_AXIS_RIGHT_X: "Stick droit, axe horizontal",
	JOY_AXIS_RIGHT_Y: "Stick droit, axe vertical",
	JOY_AXIS_TRIGGER_LEFT: "Gâchette gauche (L2)",
	JOY_AXIS_TRIGGER_RIGHT: "Gâchette droite (R2)",
}

const _UNKNOWN_AXIS_TEXTS: Dictionary[int, String] = {
	JOY_AXIS_LEFT_X: "Stick gauche, axe horizontal",
	JOY_AXIS_LEFT_Y: "Stick gauche, axe vertical",
	JOY_AXIS_RIGHT_X: "Stick droit, axe horizontal",
	JOY_AXIS_RIGHT_Y: "Stick droit, axe vertical",
	JOY_AXIS_TRIGGER_LEFT: "Gâchette gauche",
	JOY_AXIS_TRIGGER_RIGHT: "Gâchette droite",
}
