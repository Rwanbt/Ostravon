extends SceneTree

# V0.2 builder. It keeps the V0.1 map as the base (same layout, same relief,
# same refuge and player) and replaces what the human review rejected:
#   - the native mesh terrain becomes a real Terrain3D terrain with PBR maps,
#   - vegetation is redistributed in clusters and drawn with MultiMesh,
#   - every placement is anchored on its whole footprint instead of its centre,
#   - harvestable pines come back through PhysicalTimber with independent ids.
#
# Nothing is deleted from V0.1: its scene stays the reference and is only read.

const Builder = preload("res://labs/world_lab_v02/terrain3d_builder.gd")
const Layout = preload("res://labs/world_lab/world_lab_layout.gd")
const WorldLabScript = preload("res://labs/world_lab_v02/world_lab_v02.gd")
const Vegetation = preload("res://labs/world_lab_v02/vegetation_builder.gd")

const V1_SCENE := "res://labs/world_lab/world_lab.tscn"
const OUT_DIR := "res://labs/world_lab_v02"
const SCENE_PATH := OUT_DIR + "/world_lab_v02.tscn"
const MANIFEST_PATH := OUT_DIR + "/placement_manifest_v02.json"

const PINE_SCENE := "res://assets/environment/forestry/ostravon-pine-intact.glb"
# Two extra silhouettes produced with Sapling. The generator falls back to the
# shipped pine when a variant is absent, so the map always builds.
const PINE_VARIANTS: Array[String] = [
	PINE_SCENE,
	"res://assets/environment/forestry/ostravon-pine-variant-a.glb",
	"res://assets/environment/forestry/ostravon-pine-variant-b.glb",
]
const STONE_SCENE := "res://assets/objects/ostravon-rock-variant-a.glb"
const LOG_SCENE := "res://assets/environment/forestry/ostravon-pine-log.glb"
const STUMP_SCENE := "res://assets/environment/forestry/ostravon-pine-stump.glb"

const STONE_RESOURCE_ASSET := "ostravon-stone-cell-deposit"
const IRON_RESOURCE_ASSET := "ostravon-fer-cellulaire-v01"

const TREE_COUNT := 380
const TIMBER_COUNT := 6
const STONE_COUNT := 40
const HARVESTABLE_STONE_COUNT := 4
const IRON_COUNT := 8
const LOG_COUNT := 12
const STUMP_COUNT := 8

## Every pine variant is normalised to this height before instance scaling, so
## three different silhouettes still read as the same species.
const PINE_HEIGHT := 7.6
const PINE_TRUNK_RADIUS := 0.34

const TREE_FOOTPRINT := 0.45
const STONE_FOOTPRINT := 0.70
const LOG_FOOTPRINT := 1.10
const DEPOSIT_FOOTPRINT := 1.20
const TREE_SINK := 0.05
const STONE_SINK := 0.22

## Forest patches: a natural stand is clustered, not uniform over a disc.
const PATCHES: Array[Dictionary] = [
	{"center": Vector2(58.0, 96.0), "radius": 58.0, "count": 170},
	{"center": Vector2(-22.0, 98.0), "radius": 46.0, "count": 110},
	{"center": Vector2(126.0, 44.0), "radius": 40.0, "count": 60},
	{"center": Vector2(-96.0, 24.0), "radius": 44.0, "count": 40},
]

var _builder := Builder.new()
var _rng := RandomNumberGenerator.new()
var _placements: Array[Dictionary] = []
var _occupied: Array[Dictionary] = []
var _variants: Array[PackedScene] = []
var _variant_counts := [0, 0, 0]
var _variant_scale: Array[float] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	if WorldLabScript == null:
		printerr("V02_FAIL runtime script did not compile")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_rng.seed = Layout.SEED
	_load_variants()
	var terrain := _builder.create_node()
	root.add_child(terrain)
	await process_frame
	if not _builder.import(terrain):
		printerr("V02_FAIL terrain import")
		quit(1)
		return
	_builder.save(terrain)
	_builder.bind(terrain)
	var base := (load(V1_SCENE) as PackedScene).instantiate() as Node3D
	if base == null:
		printerr("V02_FAIL base scene")
		quit(1)
		return
	_strip_v1(base)
	base.name = "WorldLabV02"
	base.set_script(WorldLabScript)
	_attach(terrain, base)
	_add_sign(base)
	_scatter_stones()
	_scatter_vegetation()
	_scatter_timber()
	_scatter_deadwood()
	_scatter_deposits()
	_build_tree_collisions(base)
	_build_stone_collisions(base)
	if not _save_scene(base):
		quit(1)
		return
	if not _save_manifest():
		quit(1)
		return
	print("WORLD_LAB_V02_OK scene=", SCENE_PATH, " manifest=", MANIFEST_PATH)
	print("WORLD_LAB_V02_COUNTS trees=", _kind_count("pine"), " timber=",
		_kind_count("timber"), " stones=", _kind_count("stone"), " deposits=",
		_kind_count("deposit"), " logs=", _kind_count("log"), " stumps=",
		_kind_count("stump"), " variants=", _variant_counts)
	quit(0)


func _load_variants() -> void:
	for path: String in PINE_VARIANTS:
		var scene := load(path) as PackedScene
		if scene == null:
			push_warning("World Lab V0.2: missing pine variant %s, using the shipped pine." % path)
			scene = load(PINE_VARIANTS[0]) as PackedScene
		_variants.append(scene)
		_variant_scale.append(PINE_HEIGHT / maxf(_scene_height(scene), 0.5))


# Measured on the imported mesh, never on an authored constant: the three
# sources have different native heights and must still share one scale range.
func _scene_height(scene: PackedScene) -> float:
	var holder := scene.instantiate()
	var box := _node_bounds(holder, Transform3D.IDENTITY)
	holder.free()
	return box.size.y


func _node_bounds(node: Node, transform: Transform3D) -> AABB:
	var box := AABB()
	var first := true
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = transform * (node as MeshInstance3D).mesh.get_aabb()
		first = false
	for child: Node in node.get_children():
		var child_transform := transform
		if child is Node3D:
			child_transform = transform * (child as Node3D).transform
		var child_box := _node_bounds(child, child_transform)
		if child_box.size == Vector3.ZERO:
			continue
		box = child_box if first else box.merge(child_box)
		first = false
	return box


# The base scene is a read-only reference: the V0.1 terrain and its vegetation
# are removed from the instance only, never from the file or from V0.1 itself.
func _strip_v1(base: Node3D) -> void:
	for name: String in ["Terrain", "Pines", "PineCollisions", "DecorativeStones",
			"StoneCollisions", "WorldLabSign", "Resources"]:
		var node := base.get_node_or_null(name)
		if node != null:
			base.remove_child(node)
			node.free()
	var resources := Node3D.new()
	resources.name = "Resources"
	base.add_child(resources)
	resources.owner = base


func _attach(terrain: Node3D, base: Node3D) -> void:
	if terrain.get_parent() != null:
		terrain.get_parent().remove_child(terrain)
	base.add_child(terrain)
	terrain.owner = base


# ---------------------------------------------------------------- placements

func _scatter_vegetation() -> void:
	var placed := 0
	var attempts := 0
	while placed < TREE_COUNT and attempts < 60000:
		attempts += 1
		var patch: Dictionary = _pick_patch()
		var point := _candidate(patch["center"], float(patch["radius"]))
		var rules := {
			"spacing": 3.2, "slope": 0.56, "path_margin": Layout.PATH_MARGIN["pine"],
			"clearing_min": 21.0, "refuge_min": 9.0, "spawn_min": 13.0,
		}
		if not _is_valid(point, rules):
			continue
		var variant := _variant_for(point)
		var instance := _rng.randf_range(0.78, 1.24)
		_place("pine", point, rules, {
			"variant": variant,
			"footprint": TREE_FOOTPRINT,
			"sink": TREE_SINK,
			"scale": instance * _variant_scale[variant],
			"height": PINE_HEIGHT * instance,
			"trunk_radius": PINE_TRUNK_RADIUS * instance,
		})
		placed += 1


const TIMBER_CONTRACTS := ["ostravon-pine", "ostravon-pin-eleve", "ostravon-pin-trapu"]


func _scatter_timber() -> void:
	var placed := 0
	var attempts := 0
	while placed < TIMBER_COUNT and attempts < 20000:
		attempts += 1
		var point := _candidate(Layout.CLEARING, 26.0)
		var rules := {
			"spacing": 6.5, "slope": 0.40, "path_margin": 3.5,
			"clearing_min": 12.0, "refuge_min": 8.0, "spawn_min": 12.0,
		}
		if not _is_valid(point, rules):
			continue
		_place("timber", point, rules, {
			"tree_contract": TIMBER_CONTRACTS[placed % TIMBER_CONTRACTS.size()],
			"footprint": 0.0,
			"sink": 0.0,
			"scale": 1.0,
		})
		placed += 1


func _scatter_stones() -> void:
	var placed := 0
	var attempts := 0
	while placed < STONE_COUNT and attempts < 20000:
		attempts += 1
		var point := _candidate(Layout.ROCKY if placed % 3 else Layout.CLEARING, 30.0)
		var rules := {
			"spacing": 3.6, "slope": 0.62, "path_margin": Layout.PATH_MARGIN["stone"],
			"clearing_min": 8.0, "refuge_min": 7.0, "spawn_min": 9.0,
		}
		if not _is_valid(point, rules):
			continue
		_place("stone", point, rules, {
			"footprint": STONE_FOOTPRINT,
			"sink": STONE_SINK,
			"scale": _rng.randf_range(0.85, 1.55),
		})
		placed += 1


func _scatter_deadwood() -> void:
	var logs := 0
	var stumps := 0
	var attempts := 0
	while (logs < LOG_COUNT or stumps < STUMP_COUNT) and attempts < 24000:
		attempts += 1
		var want_log := logs < LOG_COUNT and (stumps >= STUMP_COUNT \
			or _rng.randf() < 0.6)
		var point := _candidate(Layout.FOREST, 60.0)
		var rules := {
			"spacing": 5.0, "slope": 0.45, "path_margin": 2.0,
			"clearing_min": 10.0, "refuge_min": 8.0, "spawn_min": 10.0,
		}
		if not _is_valid(point, rules):
			continue
		if want_log:
			_place("log", point, rules, {
				"footprint": LOG_FOOTPRINT, "sink": 0.10,
				"scale": _rng.randf_range(0.85, 1.15),
			})
			logs += 1
		else:
			_place("stump", point, rules, {
				"footprint": 0.55, "sink": 0.06,
				"scale": _rng.randf_range(0.85, 1.25),
			})
			stumps += 1


func _scatter_deposits() -> void:
	var stones := 0
	var iron := 0
	var attempts := 0
	while (stones < HARVESTABLE_STONE_COUNT or iron < IRON_COUNT) \
			and attempts < 24000:
		attempts += 1
		var stone_first := stones < HARVESTABLE_STONE_COUNT and (iron >= IRON_COUNT \
			or _rng.randf() < 0.4)
		var center := Layout.ROCKY if stone_first else Layout.IRON
		var point := _candidate(center, 24.0 if stone_first else 16.0)
		var rules := {
			"spacing": 5.5 if stone_first else 5.0, "slope": 0.55,
			"path_margin": Layout.PATH_MARGIN["stone_resource" if stone_first else "iron"],
			"clearing_min": 6.0, "refuge_min": 8.0, "spawn_min": 10.0,
		}
		if not _is_valid(point, rules):
			continue
		_place("deposit", point, rules, {
			"footprint": DEPOSIT_FOOTPRINT, "sink": 0.0,
			"scale": _rng.randf_range(0.95, 1.18) if not stone_first \
				else _rng.randf_range(0.95, 1.30),
			"harvestable": true,
			"resource": "lab_stone" if stone_first else "lab_iron_ore",
			"asset": STONE_RESOURCE_ASSET if stone_first else IRON_RESOURCE_ASSET,
			"capacity": 24 if stone_first else 23,
			"strikes": 1 if stone_first else 3,
		})
		if stone_first:
			stones += 1
		else:
			iron += 1


func _pick_patch() -> Dictionary:
	var total := 0.0
	for patch: Dictionary in PATCHES:
		total += float(patch["count"])
	var target := _rng.randf() * total
	for patch: Dictionary in PATCHES:
		target -= float(patch["count"])
		if target <= 0.0:
			return patch
	return PATCHES[0]


func _candidate(center: Vector2, radius: float) -> Vector2:
	return center + Vector2(cos(_rng.randf() * TAU), sin(_rng.randf() * TAU)) \
		* sqrt(_rng.randf()) * radius


func _is_valid(point: Vector2, rules: Dictionary) -> bool:
	var half := Layout.MAP_SIZE * 0.5 - 10.0
	if absf(point.x) > half or absf(point.y) > half:
		return false
	if _builder.height_at(point.x, point.y) < -60.0:
		return false
	var slope := _slope_at(point)
	if slope > float(rules["slope"]):
		return false
	var path_distance := float(_heightfield().nearest_path(point.x, point.y)["distance"])
	if path_distance < Layout.PATH_HALF_WIDTH + float(rules["path_margin"]):
		return false
	if point.distance_to(Layout.SPAWN) < float(rules["spawn_min"]):
		return false
	if point.distance_to(Layout.CLEARING) < float(rules["clearing_min"]):
		return false
	if point.distance_to(Layout.REFUGE) < float(rules["refuge_min"]):
		return false
	for other: Dictionary in _occupied:
		var other_point: Vector2 = other["position"]
		if point.distance_to(other_point) < (float(other["radius"]) \
				+ float(rules["spacing"])) * 0.5:
			return false
	return true


func _place(kind: String, point: Vector2, rules: Dictionary,
		options: Dictionary) -> void:
	var footprint := float(options.get("footprint", 0.5))
	var sink := float(options.get("sink", 0.0))
	var grounded := _lowest_height(point, footprint)
	var placement := {
		"id": "%s_%03d" % [kind, _kind_count(kind) + 1],
		"kind": kind,
		"position": [point.x, grounded - sink, point.y],
		"center_height": _builder.height_at(point.x, point.y),
		"lowest_height": grounded,
		"footprint_m": footprint,
		"rotation_y_deg": _rng.randf_range(0.0, 360.0),
		"scale": float(options.get("scale", 1.0)),
		"harvestable": bool(options.get("harvestable", false)),
	}
	for key: String in ["variant", "resource", "asset", "capacity", "strikes",
			"height", "trunk_radius", "tree_contract"]:
		if options.has(key):
			placement[key] = options[key]
	_placements.append(placement)
	if kind == "pine":
		var variant := int(placement.get("variant", 0))
		_variant_counts[clampi(variant, 0, 2)] += 1
	_occupied.append({"position": point, "radius": float(rules["spacing"])})


# Anchoring is the point of V0.2: an object sits on the lowest ground under its
# whole footprint, never on the centre sample that let V0.1 rocks float.
func _lowest_height(point: Vector2, footprint: float) -> float:
	var lowest := _builder.height_at(point.x, point.y)
	for index in 8:
		var angle := TAU * float(index) / 8.0
		var sample := point + Vector2(cos(angle), sin(angle)) * footprint
		lowest = minf(lowest, _builder.height_at(sample.x, sample.y))
	return lowest


func _slope_at(point: Vector2) -> float:
	var epsilon := 1.5
	var dx := _builder.height_at(point.x + epsilon, point.y) \
		- _builder.height_at(point.x - epsilon, point.y)
	var dz := _builder.height_at(point.x, point.y + epsilon) \
		- _builder.height_at(point.x, point.y - epsilon)
	return Vector2(dx, dz).length() / (2.0 * epsilon)


func _heightfield() -> RefCounted:
	return _builder.get("_heightfield") as RefCounted


func _variant_for(point: Vector2) -> int:
	if _variants.size() < 3:
		return 0
	# Deterministic but spatially mixed: patches alternate, individuals vary.
	var noise := sin(point.x * 0.083 + point.y * 0.041) * 0.5 + 0.5
	var pick := int(noise * 3.4 + _rng.randf() * 1.1)
	return clampi(pick, 0, 2)


func _kind_count(kind: String) -> int:
	var count := 0
	for placement: Dictionary in _placements:
		if str(placement["kind"]) == kind:
			count += 1
	return count


# ------------------------------------------------------------------ geometry

func _build_tree_collisions(base: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "TreeCollisions"
	base.add_child(body)
	body.owner = base
	for placement: Dictionary in _placements:
		if str(placement["kind"]) != "pine":
			continue
		var position: Array = placement["position"]
		var height := float(placement.get("height", PINE_HEIGHT))
		var radius := float(placement.get("trunk_radius", PINE_TRUNK_RADIUS))
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		var collision := CollisionShape3D.new()
		collision.name = str(placement["id"]) + "Shape"
		collision.position = Vector3(float(position[0]), float(position[1])
			+ shape.height * 0.5, float(position[2]))
		collision.shape = shape
		body.add_child(collision)
		collision.owner = base


# Decorative rocks are drawn as MultiMesh instances, which cannot carry
# collision. Only the significant ones (scale >= 0.95) get a collider, so the
# player stops walking through a boulder without paying for 40 pebbles.
func _build_stone_collisions(base: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "StoneCollisions"
	base.add_child(body)
	body.owner = base
	var count := 0
	for placement: Dictionary in _placements:
		if str(placement["kind"]) != "stone":
			continue
		var scale := float(placement["scale"])
		if scale < 0.95:
			continue
		var position: Array = placement["position"]
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.45, 1.05, 1.05) * scale
		var collision := CollisionShape3D.new()
		collision.name = str(placement["id"]) + "Shape"
		collision.position = Vector3(float(position[0]), float(position[1])
			+ shape.size.y * 0.45, float(position[2]))
		collision.shape = shape
		body.add_child(collision)
		collision.owner = base
		count += 1
	print("STONE_COLLISIONS ", count)


func _add_sign(base: Node3D) -> void:
	var sign := Label3D.new()
	sign.name = "WorldLabSign"
	sign.text = "WORLD LAB V0.2 — Terrain3D\nSeed %d" % Layout.SEED
	sign.position = Vector3(Layout.SPAWN.x,
		_builder.height_at(Layout.SPAWN.x, Layout.SPAWN.y) + 2.6, Layout.SPAWN.y)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.font_size = 64
	sign.pixel_size = 0.0035
	sign.outline_size = 10
	base.add_child(sign)
	sign.owner = base


# ------------------------------------------------------------------- outputs

func _save_scene(base: Node3D) -> bool:
	var packed := PackedScene.new()
	var error := packed.pack(base)
	if error != OK:
		printerr("V02_FAIL pack ", error_string(error))
		return false
	error = ResourceSaver.save(packed, SCENE_PATH)
	if error != OK:
		printerr("V02_FAIL save ", error_string(error))
		return false
	return true


func _save_manifest() -> bool:
	var data := {
		"schema_version": 2,
		"generator": "res://labs/world_lab_v02/world_lab_v02_generator.gd",
		"scene": SCENE_PATH,
		"seed": Layout.SEED,
		"terrain": "terrain3d",
		"map_size_m": Layout.MAP_SIZE,
		"counts": {
			"pines": _kind_count("pine"),
			"timber": _kind_count("timber"),
			"stones": _kind_count("stone"),
			"deposits": _kind_count("deposit"),
			"logs": _kind_count("log"),
			"stumps": _kind_count("stump"),
			"harvestable": _kind_count("deposit") + _kind_count("timber"),
			"variants": _variant_counts,
		},
		"placements": _placements,
	}
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.WRITE)
	if file == null:
		printerr("V02_FAIL manifest")
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true
