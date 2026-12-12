class_name GamepadGlyphs
extends RefCounted

## Textures de glyphes de manette pour les interfaces du prototype.
##
## Le module ne dépend d'aucun asset importé : chaque glyphe est un SVG minimal
## original, rasterisé à la demande par Image.load_svg_from_string puis mis en
## cache par famille et par taille physique. Aucun singleton, aucun autoload.
##
## La taille demandée reste une taille logique d'interface ; la texture produite
## suit l'échelle de la fenêtre pour rester nette quand le canevas est étiré.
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
## Upper bound on the rasterised texture, so a 4K window cannot ask for a huge
## atlas entry; the physical size of a glyph stays far below this.
const MAX_RASTER_SIZE: int = 512
## A stretch beyond this is not worth the memory: the glyph stays sharp enough.
const MAX_DISPLAY_SCALE: float = 4.0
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


## Rasterises the SVG at the physical pixel count the interface will draw, so the
## glyph is never upscaled by the canvas stretch. size stays the logical size the
## caller asks for; the texture may be larger on a stretched or high-DPI window.
func _render(body: String, size: int, key: String) -> Texture2D:
	var raster := _raster_size(size)
	var cache_key := "%s/%d" % [key, raster]
	if _cache.has(cache_key):
		return _cache[cache_key]
	var image := Image.new()
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">%s</svg>' % body
	var error := image.load_svg_from_string(svg, float(raster) / VIEWBOX_SIZE)
	if error != OK:
		push_warning("GamepadGlyphs: SVG rasterization failed (%s, error %d)." % [cache_key, error])
		return null
	var texture := ImageTexture.create_from_image(image)
	_cache[cache_key] = texture
	return texture


## Display size in physical pixels: the project stretches the canvas to the
## window, so a texture built at the logical size would be resampled up and turn
## blurry. One extra pixel covers the fractional remainder of the stretch.
static func _raster_size(size: int) -> int:
	var logical := clampi(size, MIN_TEXTURE_SIZE, MAX_TEXTURE_SIZE)
	return clampi(ceili(float(logical) * _display_scale()), logical, MAX_RASTER_SIZE)


## Stretch ratio between the logical canvas and the real window. Headless runs
## and an unstretched window both report one.
static func _display_scale() -> float:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return 1.0
	var logical_width := tree.root.get_visible_rect().size.x
	if logical_width <= 0.0:
		return 1.0
	var stretched := tree.root.get_stretch_transform().get_scale().x
	if stretched > 1.0:
		return minf(stretched, MAX_DISPLAY_SCALE)
	var window_width := float(DisplayServer.window_get_size().x)
	return clampf(window_width / logical_width, 1.0, MAX_DISPLAY_SCALE)


func _button_body(button: int) -> String:
	var visual := _family_visual()
	match button:
		JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y:
			var faces := _PLAYSTATION_FACE if visual == Family.PLAYSTATION else _XBOX_FACE

			return '<circle cx="32" cy="32" r="26" fill="%s"/>' % _CAP_COLOR + _mark_path(faces[button])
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
			return _DPAD_SHAPE + _DPAD_HIGHLIGHTS.get(button, "")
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
	return _STICK_SHAPE + _mark_path(letter, 3.8) + arrow


func _stick_click_body(side: String) -> String:
	var letter := _STICK_LETTER_L if side == "left" else _STICK_LETTER_R
	return _STICK_CLICK_SHAPE + '<g transform="translate(0 6)">%s</g>' % _mark_path(letter, 3.8)


func _shoulder_body(side: String, visual: Family) -> String:
	var letter := _LETTER_L if side == "left" else _LETTER_R
	var mark := _MARK_B if visual == Family.XBOX else _MARK_1
	return _SHOULDER_SHAPE + _mark_path(letter + mark, 4.0)


func _trigger_body(side: String, visual: Family) -> String:
	var letter := _TRIGGER_LETTER_L if side == "left" else _TRIGGER_LETTER_R
	var mark := _TRIGGER_MARK_T if visual == Family.XBOX else _TRIGGER_MARK_2
	return _TRIGGER_SHAPE + _mark_path(letter + mark, 4.0)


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

const _CAP_COLOR := "#F4F7FA"
const _INK_COLOR := "#16202A"

const _XBOX_FACE: Dictionary[int, String] = {
	JOY_BUTTON_A: "M21 45L32 19L43 45M25 36H39",
	JOY_BUTTON_B: "M23 19H33C46 19 46 32 33 32H23M33 32C47 32 47 45 33 45H23V19",
	JOY_BUTTON_X: "M22 19L42 45M42 19L22 45",
	JOY_BUTTON_Y: "M21 19L32 33L43 19M32 33V45",
}

const _PLAYSTATION_FACE: Dictionary[int, String] = {
	JOY_BUTTON_A: "M22 22L42 42M42 22L22 42",
	JOY_BUTTON_B: "M32 20A12 12 0 1 1 32 44A12 12 0 1 1 32 20Z",
	JOY_BUTTON_X: "M21 21H43V43H21Z",
	JOY_BUTTON_Y: "M32 19L45 42H19Z",
}


static func _mark_path(path: String, width: float = 4.5) -> String:
	return '<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-linecap="round" stroke-linejoin="round"/>' % [path, _INK_COLOR, width]


const _BACK_BODY := '<circle cx="32" cy="32" r="26" fill="%s"/><path d="M22 33V24H34V28M30 30H43V40H30Z" fill="none" stroke="%s" stroke-width="3.5" stroke-linejoin="round"/>' % [_CAP_COLOR, _INK_COLOR]

const _START_BODY := '<rect x="9" y="17" width="46" height="30" rx="8" fill="%s"/><path d="M23 24H41M23 32H41M23 40H41" stroke="%s" stroke-width="4" stroke-linecap="round"/>' % [_CAP_COLOR, _INK_COLOR]

const _GUIDE_BODY := '<circle cx="32" cy="32" r="24" fill="%s"/><path d="M21 31L32 21L43 31M24 29V42H40V29" fill="none" stroke="%s" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/>' % [_CAP_COLOR, _INK_COLOR]

const _TOUCHPAD_BODY := '<rect x="6" y="19" width="52" height="26" rx="6" fill="%s"/><path d="M15 38H49" stroke="%s" stroke-width="2.5" stroke-linecap="round"/>' % [_CAP_COLOR, _INK_COLOR]

const _DPAD_SHAPE := '<path d="M24 8H40V24H56V40H40V56H24V40H8V24H24Z" fill="none" stroke="%s" stroke-width="3.5" stroke-linejoin="round"/>' % _CAP_COLOR

const _DPAD_HIGHLIGHTS: Dictionary[int, String] = {
	JOY_BUTTON_DPAD_UP: '<path d="M24 8H40V24H24Z" fill="%s"/>' % _CAP_COLOR,
	JOY_BUTTON_DPAD_DOWN: '<path d="M24 40H40V56H24Z" fill="%s"/>' % _CAP_COLOR,
	JOY_BUTTON_DPAD_LEFT: '<path d="M8 24H24V40H8Z" fill="%s"/>' % _CAP_COLOR,
	JOY_BUTTON_DPAD_RIGHT: '<path d="M40 24H56V40H40Z" fill="%s"/>' % _CAP_COLOR,
}

const _STICK_SHAPE := '<circle cx="32" cy="32" r="16" fill="%s"/><circle cx="32" cy="32" r="19" fill="none" stroke="%s" stroke-width="2.6"/>' % [_CAP_COLOR, _CAP_COLOR]

const _STICK_CLICK_SHAPE := '<path d="M11 26H53Q55 26 55 28V37H44V50H20V37H9V28Q9 26 11 26ZM23 11H41L32 21Z" fill="%s"/>' % _CAP_COLOR

const _SHOULDER_SHAPE := '<path d="M5 45V28Q5 17 17 17H47Q59 17 59 28V45Z" fill="%s"/>' % _CAP_COLOR

const _TRIGGER_SHAPE := '<path d="M10 7H54V42Q54 55 42 55H22Q10 55 10 42Z" fill="%s"/>' % _CAP_COLOR


const _LETTER_L := "M18 26V38H26"
const _LETTER_R := "M16 39V25H22Q27 25 27 29Q27 33 22 33H16M22 33L27 39"

const _MARK_B := "M33 26V38M33 26H37Q41 26 41 29Q41 32 37 32H33M33 32H37Q41 32 41 35Q41 38 37 38H33"
const _MARK_1 := "M36 26L38 24V38"

const _TRIGGER_LETTER_L := "M20 29V41H27"
const _TRIGGER_LETTER_R := "M18 41V28H24Q29 28 29 32Q29 36 24 36H18M24 36L29 41"
const _TRIGGER_MARK_T := "M34 29H42M38 29V41"
const _TRIGGER_MARK_2 := "M34 32Q34 29 38 29Q42 29 42 32Q42 34 38 37L34 41H42"

const _STICK_LETTER_L := "M26 24V40H38"
const _STICK_LETTER_R := "M25 40V24H32Q39 24 39 28.5Q39 33 32 33H25M32 33L39 40"


const _ARROW_LEFT := '<path d="M2 32L9 23V41Z" fill="%s"/>' % _CAP_COLOR
const _ARROW_RIGHT := '<path d="M62 32L55 23V41Z" fill="%s"/>' % _CAP_COLOR
const _ARROW_UP := '<path d="M32 2L23 9H41Z" fill="%s"/>' % _CAP_COLOR
const _ARROW_DOWN := '<path d="M32 62L23 55H41Z" fill="%s"/>' % _CAP_COLOR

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
