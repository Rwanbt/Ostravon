class_name ItemModels
extends RefCounted

# Single owner of the original GLB art: the ground field and the in-hand tool
# view must agree on which catalogue item has a model, and both fall back to
# their provisional shape when it has none.

const PATH_BY_ID: Dictionary = {
	"lab_axe": "res://assets/objects/lab_axe.glb",
	"lab_pickaxe": "res://assets/objects/lab_pickaxe.glb",
	"lab_bandage": "res://assets/objects/lab_bandage.glb",
	"lab_wood": "res://assets/objects/lab_wood.glb",
	"lab_stone": "res://assets/objects/lab_stone.glb",
	"lab_iron_ore": "res://assets/objects/lab_iron_ore.glb",
	# Grenades are ordinary catalogue items: the ground field, the bag icon and
	# the hand view share the same authored GLB.
	"lab_frag_grenade": "res://assets/objects/lab_frag_grenade.glb",
	"lab_smoke_grenade": "res://assets/objects/lab_smoke_grenade.glb",
}


static func scene_for(item_id: String) -> PackedScene:
	var path := str(PATH_BY_ID.get(item_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as PackedScene


static func has_model(item_id: String) -> bool:
	return PATH_BY_ID.has(item_id)
