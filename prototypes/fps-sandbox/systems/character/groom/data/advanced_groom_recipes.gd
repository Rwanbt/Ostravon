extends RefCounted
## Bounded anatomical starting points, not finished visual hairstyles.
## IDs are stable; options belong to AnatomicalGroom.generate exclusively.
## All recipes use canonical guide IDs and support length scales .75–1.25.
const MIN_LENGTH_SCALE: float = 0.75
const MAX_LENGTH_SCALE: float = 1.25
const RECIPES: Array[Dictionary] = [
	{"id":"straight_short_sweep","label":"Lisse court balayé","profile":0,"length_m":0.045,"guide_count":192,
		"options":{"sweep":0.65,"crown_swirl":0.40,"front_lift_m":0.008,"hairline_flow":0.50}},
	{"id":"straight_side_part","label":"Lisse mi-court, raie latérale","profile":0,"length_m":0.09,"guide_count":192,
		"options":{"sweep":0.45,"crown_swirl":0.35,"front_lift_m":0.010,"hairline_flow":0.50,"part_position":-0.30,"part_strength":0.80,"part_crown_preserve":1.0}},
	{"id":"straight_long_part","label":"Lisse long, raie centrale","profile":0,"length_m":0.28,"guide_count":384,
		"options":{"sweep":0.30,"crown_swirl":0.35,"front_lift_m":0.007,"hairline_flow":0.45,"part_position":0.0,"part_strength":0.75,"part_crown_preserve":1.0}},
	{"id":"wavy_soft","label":"Ondulations souples 2A","profile":1,"length_m":0.16,"guide_count":192,
		"options":{"sweep":-0.45,"crown_swirl":0.40,"front_lift_m":0.009,"hairline_flow":0.35,"part_position":0.20,"part_strength":0.40,"part_crown_preserve":0.75}},
	{"id":"wavy_long","label":"Ondulé long 2B","profile":2,"length_m":0.28,"guide_count":384,
		"options":{"sweep":0.55,"crown_swirl":0.45,"front_lift_m":0.010,"hairline_flow":0.50,"part_position":-0.30,"part_strength":0.80,"part_crown_preserve":1.0}},
	{"id":"curl_3a","label":"Boucles 3A","profile":4,"length_m":0.12,"guide_count":384,
		"options":{"sweep":0.35,"crown_swirl":0.40,"front_lift_m":0.010,"hairline_flow":0.35,"part_position":-0.20,"part_strength":0.60,"part_crown_preserve":1.0}},
	{"id":"coil_4a","label":"Boucles serrées 4A","profile":7,"length_m":0.12,"guide_count":384,
		"options":{"sweep":0.30,"crown_swirl":0.35,"front_lift_m":0.006,"hairline_flow":0.25}},
	{"id":"coil_4c","label":"Texture crépue 4C","profile":9,"length_m":0.12,"guide_count":384,
		"options":{"sweep":0.25,"crown_swirl":0.45,"front_lift_m":0.004,"hairline_flow":0.20}}
]

static func list_recipes() -> Array[Dictionary]:
	return RECIPES.duplicate(true)

static func get_recipe(id: String) -> Dictionary:
	for recipe: Dictionary in RECIPES:
		if recipe.id==id:
			return recipe.duplicate(true)
	return {}
