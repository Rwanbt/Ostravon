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
	"primitive_branch": "res://assets/objects/ostravon-branch-dead-v01.glb",
	"primitive_fiber": "res://assets/objects/ostravon-fiber-bundle-v01.glb",
	"primitive_rope": "res://assets/objects/ostravon-rope-v01.glb",
	"primitive_axe": "res://assets/objects/ostravon-axe-primitive-v01.glb",
	"primitive_pickaxe": "res://assets/objects/ostravon-pickaxe-primitive-v01.glb",
	"primitive_bench": "res://assets/objects/ostravon-workbench-primitive-v01.glb",
	"primitive_bow": "res://assets/objects/ostravon-bow-primitive-v01.glb",
	"primitive_arrow": "res://assets/objects/ostravon-arrow-primitive-v01.glb",
}

# Render-only aliases: no catalogue item owns them, only the world preview does.
const BUNDLE_ALIAS_BY_ID: Dictionary = {
	"primitive_arrow": "res://assets/objects/ostravon-arrow-primitive-bundle-v01.glb",
}
const ARROW_BUNDLE_MIN_UNITS := 5

# Only these travel in the hand: loading the whole catalogue into the tool view
# would grow with every new item and never be shown.
const HANDHELD_IDS: Array[String] = [
	"lab_axe", "lab_pickaxe", "primitive_axe", "primitive_pickaxe",
]

# The delivered primitive axe is 0.593911 m tall; the accepted gameplay
# contract is 0.72 m. The scale lives here so the source GLB is never edited.
const PRIMITIVE_AXE_AUTHORED_HEIGHT := 0.593911
const PRIMITIVE_AXE_GAMEPLAY_HEIGHT := 0.72
const SCALE_BY_ID: Dictionary = {
	"primitive_axe": PRIMITIVE_AXE_GAMEPLAY_HEIGHT / PRIMITIVE_AXE_AUTHORED_HEIGHT,
}

# Grip markers in the model's own space, from the Asset Factory manifests.
const GRIP_BY_ID: Dictionary = {
	"primitive_axe": Vector3(0.017623, 0.186, -0.001928),
	"primitive_pickaxe": Vector3(0.015364, 0.253, -0.001276),
}

# Cutting edge in the model's own space, from the same manifests.
const EDGE_BY_ID: Dictionary = {
	"lab_axe": Vector3(-0.122, 0.51, 0.0),
	"primitive_axe": Vector3(0.09, 0.510911, 0.021),
}


static func scene_for(item_id: String) -> PackedScene:
	var path := str(PATH_BY_ID.get(item_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as PackedScene


static func stack_scene_for(item_id: String, quantity: int) -> PackedScene:
	if item_id == "primitive_arrow" and quantity >= ARROW_BUNDLE_MIN_UNITS:
		var bundle := str(BUNDLE_ALIAS_BY_ID[item_id])
		if ResourceLoader.exists(bundle):
			return load(bundle) as PackedScene
	return scene_for(item_id)


static func has_model(item_id: String) -> bool:
	return PATH_BY_ID.has(item_id)


static func scale_for(item_id: String) -> float:
	return float(SCALE_BY_ID.get(item_id, 1.0))


static func grip_for(item_id: String) -> Vector3:
	return GRIP_BY_ID.get(item_id, Vector3.ZERO)


static func edge_for(item_id: String) -> Vector3:
	return EDGE_BY_ID.get(item_id, Vector3.ZERO)
