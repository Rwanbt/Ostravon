class_name CombatSurface
extends RefCounted
## Shared, data-driven surface identity. Coefficients are normalized gameplay
## defaults, not measured physical constants or projectile penetration ratings.

const META := &"combat_surface"
const DEFAULT := &"generic"
# label, tint, friction, bounce, roughness, metallic, cue family, pitch, burst scale
const PROFILES := {
	&"generic": ["Générique", Color(0.69, 0.85, 0.93), 0.7, 0.05, 0.65, 0, &"hard", 0.8, 1],
	&"concrete": ["Béton", Color(0.72, 0.7, 0.65), 0.85, 0.08, 0.95, 0, &"dust", 0.65, 1.2],
	&"metal": ["Métal", Color(0.76, 0.81, 0.87), 0.45, 0.22, 0.35, 0.85, &"ring", 1.3, 1],
	&"wood": ["Bois", Color(0.65, 0.4, 0.22), 0.65, 0.07, 0.82, 0, &"soft", 0.9, 0.85],
	&"glass": ["Verre", Color(0.55, 0.9, 1), 0.35, 0.12, 0.12, 0, &"brittle", 1.5, 1.3],
	&"stone": ["Roche", Color(0.53, 0.53, 0.56), 0.8, 0.1, 0.94, 0, &"hard", 0.82, 1.15],
	&"brick": ["Brique", Color(0.67, 0.31, 0.23), 0.82, 0.07, 0.92, 0, &"dust", 0.9, 1.2],
	&"asphalt": ["Asphalte", Color(0.22, 0.24, 0.27), 0.85, 0.04, 0.96, 0, &"dust", 0.7, 0.9],
	&"soil": ["Terre", Color(0.43, 0.31, 0.2), 0.78, 0.01, 0.97, 0, &"dust", 0.55, 1.3],
	&"sand": ["Sable", Color(0.82, 0.72, 0.48), 0.65, 0, 1, 0, &"dust", 0.6, 1.45],
	&"ice": ["Glace", Color(0.68, 0.84, 0.93), 0.06, 0.08, 0.18, 0, &"brittle", 1.1, 0.9],
	&"snow": ["Neige", Color(0.9, 0.94, 0.97), 0.32, 0, 1, 0, &"soft", 0.65, 1.2],
	&"rubber": ["Caoutchouc", Color(0.19, 0.22, 0.24), 0.95, 0.65, 0.88, 0, &"soft", 0.48, 0.65],
	&"plastic": ["Polymère", Color(0.32, 0.52, 0.63), 0.48, 0.14, 0.45, 0, &"soft", 1.1, 0.8],
	&"ceramic": ["Céramique", Color(0.86, 0.84, 0.73), 0.42, 0.16, 0.32, 0, &"brittle", 1.15, 1.1],
	&"fabric": ["Tissu", Color(0.41, 0.47, 0.39), 0.7, 0, 1, 0, &"soft", 0.55, 0.6],
	&"gravel": ["Gravier", Color(0.52, 0.49, 0.45), 0.72, 0.04, 0.96, 0, &"dust", 0.8, 1.1],
	&"grass": ["Herbe", Color(0.24, 0.42, 0.18), 0.68, 0.0, 0.97, 0, &"soft", 0.7, 0.8],
	&"mud": ["Boue", Color(0.29, 0.21, 0.15), 0.38, 0.0, 0.45, 0, &"soft", 0.5, 1.3],
	&"composite": ["Composite", Color(0.32, 0.36, 0.43), 0.56, 0.1, 0.53, 0.1, &"hard", 0.9, 0.8],
	&"wet_tile": ["Sol humide", Color(0.35, 0.52, 0.58), 0.22, 0.05, 0.22, 0, &"hard", 1.05, 0.8],
	&"water": ["Eau", Color(0.22, 0.53, 0.68), 0.1, 0.0, 0.15, 0, &"soft", 0.6, 1.1],
	&"target": ["Cible", Color(0.96, 0.8, 0.37), 0.6, 0, 0.75, 0, &"hard", 1, 1],
}
const SAMPLES: Array[StringName] = [&"concrete", &"metal", &"wood", &"glass", &"stone", &"brick", &"asphalt", &"soil", &"sand", &"ice", &"snow", &"rubber", &"plastic", &"ceramic", &"fabric", &"gravel", &"grass", &"mud", &"composite", &"wet_tile"]


# CharacterBody3D is driven by code, not by contact friction. These separate
# game coefficients change movement intentionally, rather than confusing the
# pairwise PhysicsMaterial coefficient with traction under a person's feet.
const LOCOMOTION := {
	&"ice": Vector2(0.15, 1.0),
	&"wet_tile": Vector2(0.45, 0.95),
	&"snow": Vector2(0.55, 0.82),
	&"sand": Vector2(0.65, 0.76),
	&"mud": Vector2(0.45, 0.62),
	&"gravel": Vector2(0.85, 0.95),
	&"grass": Vector2(0.9, 0.95),
	&"rubber": Vector2(1.15, 1.0),
	&"water": Vector2(0.65, 0.55),
}


static func locomotion(id: StringName) -> Vector2:
	return LOCOMOTION.get(id, Vector2.ONE)


static func identify(collider: Object) -> StringName:
	if collider is GunplayHitbox:
		return &"target"
	if is_instance_valid(collider):
		var id := StringName(str(collider.get_meta(META, DEFAULT)))
		if PROFILES.has(id):
			return id
	return DEFAULT


static func profile(id: StringName) -> Dictionary:
	var values: Array = PROFILES.get(id, PROFILES[DEFAULT])
	return {"label": values[0], "color": values[1], "friction": values[2],
		"bounce": values[3], "roughness": values[4], "metallic": values[5],
		"cue": values[6], "pitch": values[7], "burst_scale": values[8]}


static func tint(id: StringName) -> Color:
	return profile(id)["color"]


static func physics_material(id: StringName) -> PhysicsMaterial:
	var data := profile(id)
	var material := PhysicsMaterial.new()
	material.friction = float(data["friction"])
	material.bounce = float(data["bounce"])
	return material


static func visual_material(id: StringName) -> StandardMaterial3D:
	var data := profile(id)
	var material := StandardMaterial3D.new()
	material.albedo_color = data["color"]
	material.roughness = float(data["roughness"])
	material.metallic = float(data["metallic"])
	return material
