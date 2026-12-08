extends RefCounted

# Shared palette for the inventory V2. Reference: ARC Raiders sobriety with the
# restrained instrumentation of Star Citizen. One owner for every colour, size
# and surface used by the panel, the slots and the in-game quick access HUD.

const BACKDROP := Color(0.024, 0.043, 0.051, 0.82)
const PANEL := Color(0.055, 0.086, 0.098, 0.97)
const SURFACE := Color(0.075, 0.114, 0.129, 0.92)
const SURFACE_EMPTY := Color(0.043, 0.071, 0.082, 0.85)
const SURFACE_ACTIVE := Color(0.102, 0.157, 0.169)
const BORDER := Color(0.16, 0.24, 0.27, 0.9)
const TRACK := Color(0.115, 0.165, 0.18, 0.75)
const ACCENT := Color(0.498, 0.878, 0.831)
const TEXT := Color(0.871, 0.914, 0.925)
const MUTED := Color(0.557, 0.639, 0.663)
const WARN := Color(0.847, 0.698, 0.416)
const DROP_OK := Color(0.086, 0.196, 0.192, 0.86)
const DROP_BLOCKED := Color(0.220, 0.160, 0.106, 0.86)

const SLOT_SIZE := Vector2(84, 84)
const QUICK_SIZE := Vector2(62, 62)
const HUD_SIZE := Vector2(46, 46)
const HUD_MARGIN := 26
# Leaves room for the player weapon block (name, ammo, reload bar) that already
# owns the bottom-right corner in PlayerHud.
const HUD_BOTTOM := 118
const RADIUS := 4
const FEEDBACK_SECONDS := 1.4


static func surface(fill: Color, outline: Color, radius: int = RADIUS,
		border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style


static func weight_color(ratio: float) -> Color:
	return WARN if ratio >= 0.9 else ACCENT
