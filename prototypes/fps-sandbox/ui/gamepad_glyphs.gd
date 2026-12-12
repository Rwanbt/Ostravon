class_name GamepadGlyphs
extends RefCounted

## Textures de glyphes de manette pour les interfaces du prototype.
##
## Le module ne construit aucun tracé : chaque glyphe est un fichier SVG versionné
## sous ui/glyphs, lu une fois puis rasterisé à la demande par
## Image.load_svg_from_string et mis en cache par fichier et par taille physique.
## Aucun singleton, aucun autoload.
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

## Les glyphes sont des fichiers SVG versionnés, source unique de chaque icône.
const GLYPH_ROOT: String = "res://ui/glyphs"

const _SHARED_BUTTONS: Dictionary[int, String] = {
	JOY_BUTTON_BACK: "shared/view.svg",
	JOY_BUTTON_GUIDE: "shared/guide.svg",
	JOY_BUTTON_START: "shared/menu.svg",
	JOY_BUTTON_LEFT_STICK: "shared/stick_click_l.svg",
	JOY_BUTTON_RIGHT_STICK: "shared/stick_click_r.svg",
	JOY_BUTTON_TOUCHPAD: "shared/touchpad.svg",
}

const _DPAD_FILES: Dictionary[int, String] = {
	JOY_BUTTON_DPAD_UP: "shared/dpad_up.svg",
	JOY_BUTTON_DPAD_DOWN: "shared/dpad_down.svg",
	JOY_BUTTON_DPAD_LEFT: "shared/dpad_left.svg",
	JOY_BUTTON_DPAD_RIGHT: "shared/dpad_right.svg",
}

const _FAMILY_FACE: Dictionary[int, Dictionary] = {
	Family.XBOX: {
		JOY_BUTTON_A: "xbox/a.svg",
		JOY_BUTTON_B: "xbox/b.svg",
		JOY_BUTTON_X: "xbox/x.svg",
		JOY_BUTTON_Y: "xbox/y.svg",
	},
	Family.PLAYSTATION: {
		JOY_BUTTON_A: "playstation/cross.svg",
		JOY_BUTTON_B: "playstation/circle.svg",
		JOY_BUTTON_X: "playstation/square.svg",
		JOY_BUTTON_Y: "playstation/triangle.svg",
	},
}

const _FAMILY_SHOULDER: Dictionary[int, Dictionary] = {
	Family.XBOX: {
		JOY_BUTTON_LEFT_SHOULDER: "xbox/lb.svg",
		JOY_BUTTON_RIGHT_SHOULDER: "xbox/rb.svg",
	},
	Family.PLAYSTATION: {
		JOY_BUTTON_LEFT_SHOULDER: "playstation/l1.svg",
		JOY_BUTTON_RIGHT_SHOULDER: "playstation/r1.svg",
	},
}

const _FAMILY_TRIGGER: Dictionary[int, Dictionary] = {
	Family.XBOX: {
		JOY_AXIS_TRIGGER_LEFT: "xbox/lt.svg",
		JOY_AXIS_TRIGGER_RIGHT: "xbox/rt.svg",
	},
	Family.PLAYSTATION: {
		JOY_AXIS_TRIGGER_LEFT: "playstation/l2.svg",
		JOY_AXIS_TRIGGER_RIGHT: "playstation/r2.svg",
	},
}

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
var _sources: Dictionary[String, String] = {}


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
	return _render_file(_button_file(int(button)), size)


## Texture d'un axe sans direction : gâchette, ou stick au repos. Pour un stick
## incliné, utiliser texture_for_motion() afin de choisir la flèche.
func texture_for_axis(axis: JoyAxis, size: int = DEFAULT_TEXTURE_SIZE) -> Texture2D:
	return texture_for_motion(axis, 0.0, size)


## Texture d'un mouvement de stick ou de gâchette. Pour un stick, le signe de
## direction choisit la flèche (X : négatif = gauche ; Y : négatif = haut). Pour
## une gâchette, la direction est ignorée.
func texture_for_motion(axis: JoyAxis, direction: float = 0.0,
		size: int = DEFAULT_TEXTURE_SIZE) -> Texture2D:
	return _render_file(_motion_file(int(axis), direction), size)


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


## Rasterises the SVG file at the physical pixel count the interface will draw,
## so the glyph is never upscaled by the canvas stretch. size stays the logical
## size the caller asks for; the texture may be larger on a stretched window.
func _render_file(relative: String, size: int) -> Texture2D:
	if relative.is_empty():
		return null
	var source := _source(relative)
	if source.is_empty():
		return null
	var raster := _raster_size(size)
	var cache_key := "%s/%d" % [relative, raster]
	if _cache.has(cache_key):
		return _cache[cache_key]
	var image := Image.new()
	var error := image.load_svg_from_string(source, float(raster) / VIEWBOX_SIZE)
	if error != OK:
		push_warning("GamepadGlyphs: cannot rasterise %s (error %d)." % [relative, error])
		return null
	var texture := ImageTexture.create_from_image(image)
	_cache[cache_key] = texture
	return texture


## SVG source read once per file: the assets stay the single source of truth and
## a family switch never re-reads the disk.
func _source(relative: String) -> String:
	if _sources.has(relative):
		return _sources[relative]
	var path := "%s/%s" % [GLYPH_ROOT, relative]
	if not FileAccess.file_exists(path):
		push_warning("GamepadGlyphs: missing glyph %s." % path)
		_sources[relative] = ""
		return ""
	var text := FileAccess.get_file_as_string(path)
	_sources[relative] = text
	return text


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


## Fichier SVG du bouton demandé, relatif à GLYPH_ROOT. Vide quand le bouton
## n'a pas de glyphe dédié.
func _button_file(button: int) -> String:
	match button:
		JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y:
			return _FAMILY_FACE[_family_visual()].get(button, "")
		JOY_BUTTON_LEFT_SHOULDER:
			return _FAMILY_SHOULDER[_family_visual()].get(button, "")
		JOY_BUTTON_RIGHT_SHOULDER:
			return _FAMILY_SHOULDER[_family_visual()].get(button, "")
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			return _DPAD_FILES.get(button, "")
	return _SHARED_BUTTONS.get(button, "")


## Fichier SVG d'un axe : gâchette de la famille, ou stick avec sa flèche.
func _motion_file(axis: int, direction: float) -> String:
	match axis:
		JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT:
			return _FAMILY_TRIGGER[_family_visual()].get(axis, "")
		JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y:
			var side := "l" if axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] else "r"
			var suffix := _direction_suffix(axis, direction)
			return "shared/stick_%s%s.svg" % [side, suffix]
	return ""


## Direction d'un stick dans le vocabulaire des fichiers : vide au repos.
static func _direction_suffix(axis: int, direction: float) -> String:
	if is_zero_approx(direction):
		return ""
	var horizontal := axis == JOY_AXIS_LEFT_X or axis == JOY_AXIS_RIGHT_X
	if horizontal:
		return "_left" if direction < 0.0 else "_right"
	return "_up" if direction < 0.0 else "_down"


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
