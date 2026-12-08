class_name CombatSurface
extends RefCounted
## Gameplay surface identity; independent of visual material or damage.

const META := &"combat_surface"
const DEFAULT := &"generic"
const COLORS := {
	&"generic": Color(0.69, 0.85, 0.93),
	&"concrete": Color(0.72, 0.70, 0.65),
	&"metal": Color(0.98, 0.79, 0.35),
	&"wood": Color(0.72, 0.43, 0.22),
	&"glass": Color(0.55, 0.90, 1.0),
	&"target": Color(0.96, 0.80, 0.37),
}


static func identify(collider: Object) -> StringName:
	if collider is GunplayHitbox:
		return &"target"
	if is_instance_valid(collider):
		var id := StringName(str(collider.get_meta(META, DEFAULT)))
		if COLORS.has(id):
			return id
	return DEFAULT


static func tint(id: StringName) -> Color:
	return COLORS.get(id, COLORS[DEFAULT])
