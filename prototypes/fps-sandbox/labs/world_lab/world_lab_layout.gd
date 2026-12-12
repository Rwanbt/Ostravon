extends RefCounted

# Shared layout for the World Lab generator and runtime. Coordinates are in
# meters on the XZ plane, +Z pointing north. The seed and every zone live here
# so terrain, placements and the manifest cannot drift apart.

const SEED := 20261212
const MAP_SIZE := 512.0
const GRID := 385
## Half-width of the trail tread in metres: the trail is PATH_HALF_WIDTH * 2
## wide, and every placement keeps PATH_HALF_WIDTH + its own margin clear.
const PATH_HALF_WIDTH := 2.2

const SPAWN := Vector2(0.0, 12.0)
const CLEARING := Vector2(38.0, 44.0)
const REFUGE := Vector2(50.0, 48.0)
const FOREST := Vector2(55.0, 86.0)
const ROCKY := Vector2(98.0, 82.0)
const IRON := Vector2(128.0, 108.0)

const TREE_COUNT := 160
const STONE_COUNT := 40
const IRON_COUNT := 8
const HARVESTABLE_STONE_COUNT := 4
const CLEARING_STONE_COUNT := 4

## Minimum clearance between a placement and a trail centre, in metres. The
## generator reserves PATH_HALF_WIDTH + margin and the validator checks the
## same value: one source, so a rule change cannot silently desynchronise.
const PATH_MARGIN := {
	"pine": 3.0,
	"stone": 1.5,
	"stone_resource": 5.0,
	"iron": 5.5,
}

const PINE_SCENE := "res://assets/environment/forestry/ostravon-pine-intact.glb"
const STUMP_SCENE := "res://assets/environment/forestry/ostravon-pine-stump.glb"
const STONE_DECOR_SCENE := "res://assets/objects/ostravon-stone-deposit.glb"
const STONE_RESOURCE_ASSET := "ostravon-stone-cell-deposit"
const IRON_RESOURCE_ASSET := "ostravon-fer-cellulaire-v01"


static func paths() -> Array[PackedVector2Array]:
	return [
		PackedVector2Array([SPAWN, Vector2(16.0, 28.0), CLEARING]),
		PackedVector2Array([CLEARING, Vector2(45.0, 48.0)]),
		PackedVector2Array([CLEARING, Vector2(52.0, 62.0), Vector2(72.0, 66.0), ROCKY, IRON]),
	]


static func pads() -> Array[Dictionary]:
	return [
		{"center": SPAWN, "radius": 11.0, "raise": 0.0, "core": 0.62},
		{"center": CLEARING, "radius": 24.0, "raise": 0.0, "core": 0.65},
		{"center": ROCKY, "radius": 34.0, "raise": 6.0, "core": 0.20},
		{"center": IRON, "radius": 20.0, "raise": 3.0, "core": 0.25},
	]


static func zones() -> Dictionary:
	return {
		"spawn": {"center": SPAWN, "radius": 9.0},
		"clearing": {"center": CLEARING, "radius": 24.0},
		"refuge": {"center": REFUGE, "radius": 12.0},
		"forest": {"center": FOREST, "radius": 62.0},
		"rocky": {"center": ROCKY, "radius": 32.0},
		"iron": {"center": IRON, "radius": 18.0},
	}
