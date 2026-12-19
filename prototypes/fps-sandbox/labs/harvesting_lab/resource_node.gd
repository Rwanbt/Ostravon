extends StaticBody3D

# Mining deposit driven by its Asset Factory manifest. Two shapes of the same
# contract: volumetric cells (the exploitable volume, each with its own
# collision and damage) or the older embedded chips. The reserve is the
# deposit's, never a bag's: a strike detaches a cell that the player recovers
# separately.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")

const DEFAULT_ASSETS: Dictionary = {
	"lab_stone": "ostravon-stone-deposit",
	"lab_iron_ore": "ostravon-iron-deposit",
}
const BASE_NAME := "Base"
const FRAGMENT_PREFIX := "Frag_"
const CELL_PREFIX := "Cell_"
## A cell whose real foot sits this close to the residual base rests on it.
const ANCHOR_TOLERANCE := 0.06
## Vertical slack of a contact between a cell and what holds it up.
const CONTACT_TOLERANCE := 0.06
## A near miss may still land on a cell at a junction, but never on one across
## the residual base: the fallback only accepts a cell volume this close.
const TARGET_TOLERANCE := 0.25

var deposit := Deposit.new()
## Strikes needed to detach one cell: the material resistance, per deposit.
var strikes_per_cell: int = 1
var _damage: Dictionary = {}
var _model: Node3D
var _base: MeshInstance3D
var _fragments: Array[MeshInstance3D] = []
var _detached: Array[int] = []
var _exposed: Array[bool] = []
var _neighbours: Array[Array] = []
## Cells resting on the residual base: they never collapse.
var _anchored: Array[bool] = []
## Support links = manifest neighbourhood plus the geometric contacts found at
## load. A missing edge would otherwise collapse a group still resting on a
## neighbour the manifest forgot to list.
var _support_links: Array[Array] = []
var _cell_shapes: Dictionary = {}
var _cell_pivots: Dictionary = {}
var _cell_sizes: Dictionary = {}
## Structural debug overlay: ids, anchors, support links, destroyed cells and
## real collisions. Off by default, turned on by the lab.
var debug_draw := false
var _debug_root: Node3D
var _shape_cells: Dictionary = {}
var _shape_count := 0
var _body_mesh: MeshInstance3D
var _active_details: Array[MeshInstance3D] = []
var _label: Label3D
var _display_name: String
var _depleted_material: StandardMaterial3D
var _showing_depleted: bool = false


func configure(catalog: Catalog, resource_id: String, tool_id: String, capacity: int,
		regeneration_seconds: float = 0.0, asset_id: String = "",
		alternate_tool_id: String = "") -> Error:
	var result := deposit.configure(catalog, resource_id, tool_id, capacity,
		regeneration_seconds, alternate_tool_id)
	if result != OK:
		return result
	collision_mask = 0
	var asset := asset_id if not asset_id.is_empty() \
		else str(DEFAULT_ASSETS.get(resource_id, ""))
	if not _build_model(asset, resource_id):
		if resource_id == "lab_wood":
			_build_tree()
		else:
			_build_rock(resource_id == "lab_iron_ore")
	_display_name = catalog.definition(resource_id)["display_name"]
	_depleted_material = _material(Color("454548"))
	_label = Label3D.new()
	_label.text = _display_name
	_label.position.y = 2.25 if resource_id == "lab_wood" else 1.30
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.004
	add_child(_label)
	refresh_visual()
	return OK


func _build_model(asset_id: String, resource_id: String) -> bool:
	if asset_id.is_empty():
		return false
	var path := "res://assets/objects/%s.glb" % asset_id
	if not ResourceLoader.exists(path):
		return false
	var manifest := _load_manifest("res://assets/objects/%s.manifest.json" % asset_id)
	var scene := load(path) as PackedScene
	var model := scene.instantiate() as Node3D if scene != null else null
	if model == null:
		return false
	add_child(model)
	_model = model
	_base = model.find_child(BASE_NAME, true, false) as MeshInstance3D
	for child in model.get_children():
		var part := child as MeshInstance3D
		if part == null:
			continue
		if str(part.name).begins_with(CELL_PREFIX) or str(part.name).begins_with(FRAGMENT_PREFIX):
			_fragments.append(part)
	if _base == null or _fragments.is_empty() or not _verify_manifest(manifest, resource_id):
		return false
	for index in _fragments.size():
		_exposed.append(true)
		_neighbours.append([])
	var cells: Variant = manifest.get("cells", [])
	if not cells is Array or (cells as Array).is_empty():
		_install_silhouette_collision()
		return true
	_install_cell_collisions(manifest)
	_build_support_graph(manifest)
	return true


func _load_manifest(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


# The manifest is the producer's contract: the piece list and the pickup
# identity must match what the game configures. A mismatch falls back to the
# provisional shapes instead of running on a broken asset.
func _verify_manifest(manifest: Dictionary, resource_id: String) -> bool:
	if manifest.is_empty() or str(manifest.get("pickup_catalogue_id", "")) != resource_id:
		return false
	var cells: Variant = manifest.get("cells", [])
	if cells is Array and not cells.is_empty():
		return cells.size() == _fragments.size()
	var rows: Variant = manifest.get("fragments", [])
	return rows is Array and rows.size() == _fragments.size()


# One convex hull per cell plus the residual base, as the contract defines them.
# Shapes stay registered and are disabled on detachment, so the shape index a
# strike reports keeps pointing at the same cell.
func _install_cell_collisions(manifest: Dictionary) -> void:
	var by_id: Dictionary = {}
	for index in _fragments.size():
		by_id[str(_fragments[index].name)] = index
	var rows: Variant = manifest.get("cells", [])
	if not rows is Array:
		return
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var id := str((row as Dictionary).get("id", ""))
		if not by_id.has(id):
			continue
		var index: int = by_id[id]
		var pivot := _vector((row as Dictionary).get("pivot_godot_m", []))
		var dimensions := _vector((row as Dictionary).get("dimensions_godot_m", []))
		_cell_pivots[index] = pivot
		_cell_sizes[index] = dimensions
		var shape := _convex((row as Dictionary).get("collision", {}))
		if shape != null:
			_add_indexed_shape(shape, pivot, index)
		_exposed[index] = bool((row as Dictionary).get("exposed", true))
		var links: Array = []
		for link: Variant in (row as Dictionary).get("neighbours", []):
			links.append(str(link))
		_neighbours[index] = links
	_install_base_collision(_convex(manifest.get("residual_base", {}).get("collision", {})))


func _install_silhouette_collision() -> void:
	if _base == null or _base.mesh == null:
		return
	var shape := _base.mesh.create_trimesh_shape()
	if shape == null:
		return
	_add_collision(shape, Vector3.ZERO)


func _install_base_collision(shape: Shape3D) -> void:
	if shape == null:
		_install_silhouette_collision()
		return
	_add_collision(shape, Vector3.ZERO)


# Support is strictly downward: a cell rests on the residual base or on cells
# whose top reaches its lower half. A side-by-side neighbour exposes a cell, it
# never holds it up — treating lateral contact as support is exactly what left
# a cell hanging in the air above the deposit. The manifest neighbourhood is
# kept for exposure only.
func _build_support_graph(_manifest: Dictionary) -> void:
	for index in _fragments.size():
		_support_links.append([])
	for index in _fragments.size():
		_anchored.append(_on_base(index))
		var holders: Array = []
		for other in range(_fragments.size()):
			if other != index and _holds_up(other, index):
				holders.append(other)
		_support_links[index] = holders


func _on_base(index: int) -> bool:
	if _base == null:
		return false
	var box := _base.get_aabb()
	var pivot: Vector3 = _cell_pivots.get(index, Vector3.ZERO)
	var size: Vector3 = _cell_sizes.get(index, Vector3.ZERO)
	var inside_x := absf(pivot.x) <= box.size.x * 0.5 + CONTACT_TOLERANCE
	var inside_z := absf(pivot.z) <= box.size.z * 0.5 + CONTACT_TOLERANCE
	return _bottom(index) <= box.end.y + ANCHOR_TOLERANCE and inside_x and inside_z


# "other" holds "index" up when its top reaches the lower half of "index" and
# the two overlap horizontally. Anything else is a lateral or floating contact.
func _holds_up(other: int, index: int) -> bool:
	var top := _top(other)
	if top > _centre(index) + CONTACT_TOLERANCE or top < _bottom(index) - CONTACT_TOLERANCE:
		return false
	return _overlaps_horizontal(other, index)


func _overlaps_horizontal(first: int, second: int) -> bool:
	var a: Vector3 = _cell_pivots.get(first, Vector3.ZERO)
	var b: Vector3 = _cell_pivots.get(second, Vector3.ZERO)
	var sa: Vector3 = _cell_sizes.get(first, Vector3.ZERO)
	var sb: Vector3 = _cell_sizes.get(second, Vector3.ZERO)
	return absf(a.x - b.x) <= (sa.x + sb.x) * 0.5 + CONTACT_TOLERANCE \
		and absf(a.z - b.z) <= (sa.z + sb.z) * 0.5 + CONTACT_TOLERANCE


func _bottom(index: int) -> float:
	var pivot: Vector3 = _cell_pivots.get(index, Vector3.ZERO)
	var size: Vector3 = _cell_sizes.get(index, Vector3.ZERO)
	return pivot.y - size.y * 0.5


func _top(index: int) -> float:
	var pivot: Vector3 = _cell_pivots.get(index, Vector3.ZERO)
	var size: Vector3 = _cell_sizes.get(index, Vector3.ZERO)
	return pivot.y + size.y * 0.5


func _centre(index: int) -> float:
	return (_cell_pivots.get(index, Vector3.ZERO) as Vector3).y


# A cell is held when it rests on the base or on a cell that is itself held.
# One fixpoint over the downward links, never a structural simulation.
func _unsupported_cells() -> Array:
	if _support_links.is_empty() or _anchored.is_empty():
		return []
	var held: Dictionary = {}
	for index in _fragments.size():
		if not _detached.has(index) and _anchored[index]:
			held[index] = true
	var changed := true
	while changed:
		changed = false
		for index in _fragments.size():
			if held.has(index) or _detached.has(index):
				continue
			for holder: int in _support_links[index]:
				if held.has(holder):
					held[index] = true
					changed = true
					break
	var loose: Array = []
	for index in _fragments.size():
		if not _detached.has(index) and not held.has(index):
			loose.append(index)
	return loose


func _add_indexed_shape(shape: Shape3D, at: Vector3, fragment_index: int) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = at
	add_child(collision)
	# The physics shape index follows registration order: keep the mapping so a
	# strike reports the exact cell it hit.
	_cell_shapes[fragment_index] = collision
	_shape_cells[_shape_count] = fragment_index
	_shape_count += 1


func _convex(row: Variant) -> ConvexPolygonShape3D:
	if not row is Dictionary:
		return null
	if str((row as Dictionary).get("kind", "")) != "convex_hull":
		return null
	var points := _points((row as Dictionary).get("points_godot_m", []))
	if points.size() < 4:
		return null
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


func _points(values: Variant) -> PackedVector3Array:
	var points := PackedVector3Array()
	if not values is Array:
		return points
	for value: Variant in values:
		if value is String:
			var parts := (value as String).split(" ", false)
			if parts.size() == 3:
				points.append(Vector3(float(parts[0]), float(parts[1]), float(parts[2])))
		elif value is Array and (value as Array).size() == 3:
			points.append(Vector3(float(value[0]), float(value[1]), float(value[2])))
	return points


func _vector(values: Variant) -> Vector3:
	if not values is Array or (values as Array).size() != 3:
		return Vector3.ZERO
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


# Horizontal reach of the deposit, used to keep detached material outside it.
func footprint_radius() -> float:
	var bounds := _visual_bounds()
	return maxf(bounds.size.x, bounds.size.z) * 0.5


# Strikes the cell nearest the impact, preferring the exact cell the collision
# reported. Each cell keeps its own damage until it detaches, whatever the
# player aims at meanwhile, and a partially damaged cell never produces a
# resource: the material comes loose on the final strike only.
func strike_cell(impact: Vector3, shape_index: int = -1) -> Dictionary:
	var chosen := _resolve_cell(impact, shape_index)
	if chosen < 0:
		return {"hit": false, "detached": false, "position": Vector3.ZERO, "progress": 0,
			"collapsed": []}
	var taken := int(_damage.get(chosen, 0)) + 1
	if taken < strikes_per_cell:
		_damage[chosen] = taken
		return {"hit": true, "detached": false, "position": Vector3.ZERO, "progress": taken,
			"collapsed": []}
	_damage.erase(chosen)
	_detach(chosen)
	# Cells that lost every path to the base come down with their material.
	var collapsed: Array = []
	for index in _unsupported_cells():
		_detach(index)
		collapsed.append(_fragments[index].global_position)
	return {"hit": true, "detached": true, "position": _fragments[chosen].global_position,
		"progress": strikes_per_cell, "collapsed": collapsed}


func _detach(index: int) -> void:
	_detached.append(index)
	_fragments[index].hide()
	if _cell_shapes.has(index):
		(_cell_shapes[index] as CollisionShape3D).set_deferred("disabled", true)
	for id: String in _neighbours[index]:
		for other in _fragments.size():
			if str(_fragments[other].name) == id:
				_exposed[other] = true


func _resolve_cell(impact: Vector3, shape_index: int) -> int:
	if _shape_cells.has(shape_index):
		var reported: int = _shape_cells[shape_index]
		if _is_open(reported):
			return reported
	elif shape_index >= 0 and not _cell_sizes.is_empty():
		# A direct ray on the residual base never designates a cell behind it:
		# the base is inert rubble, not an exploitable surface.
		return -1
	var cellular := not _cell_sizes.is_empty()
	return _nearest_open(impact, TARGET_TOLERANCE if cellular else INF)


func _is_open(index: int) -> bool:
	return index >= 0 and index < _fragments.size() \
		and not _detached.has(index) and _exposed[index]


func _nearest_open(impact: Vector3, max_distance: float = INF) -> int:
	var best := -1
	var best_distance := INF
	for index in _fragments.size():
		if not _is_open(index):
			continue
		var distance := _distance_to_cell(impact, index)
		if distance > max_distance or distance >= best_distance:
			continue
		best = index
		best_distance = distance
	return best


# Distance from the impact to the cell volume, not its pivot: a junction hit
# belongs to the cell whose surface it actually touches.
func _distance_to_cell(impact: Vector3, index: int) -> float:
	var fragment := _fragments[index]
	var box: AABB = fragment.global_transform * fragment.get_aabb()
	var delta := (impact - box.get_center()).abs() - box.size * 0.5
	return Vector3(maxf(delta.x, 0.0), maxf(delta.y, 0.0), maxf(delta.z, 0.0)).length()


# Damage of the cell nearest the impact, for the aim feedback.
# Cells that would fall if nothing more held them: always zero after a strike.
func unsupported_count() -> int:
	return _unsupported_cells().size()


func cell_state(impact: Vector3, shape_index: int = -1) -> Dictionary:
	var chosen := _resolve_cell(impact, shape_index)
	if chosen < 0:
		return {"progress": 0, "required": 0}
	return {"progress": int(_damage.get(chosen, 0)), "required": strikes_per_cell}


func restore_fragments() -> void:
	_detached.clear()
	_damage.clear()
	for index in _fragments.size():
		_fragments[index].show()
		_exposed[index] = true
		if _cell_shapes.has(index):
			(_cell_shapes[index] as CollisionShape3D).set_deferred("disabled", false)


func fragment_count() -> int:
	return _fragments.size()


func fragments_visible() -> int:
	var count := 0
	for fragment in _fragments:
		if fragment.visible:
			count += 1
	return count


# Foot point of every visible cell, in the deposit's space: lets a test check
# the geometry itself, independently of the support graph.
func visible_cell_feet() -> Array:
	var feet: Array = []
	for index in _fragments.size():
		if _detached.has(index) or not _fragments[index].visible:
			continue
		var pivot: Vector3 = _cell_pivots.get(index, Vector3.ZERO)
		feet.append(Vector3(pivot.x, _bottom(index), pivot.z))
	return feet


func base_visible() -> bool:
	return _base == null or _base.visible


# Forgiving aim: the collision may cover only part of the silhouette, so a
# strike on the visible shell is resolved against the model bounds instead.
func aim_hit(origin: Vector3, direction: Vector3, reach: float) -> Dictionary:
	var bounds := _visual_bounds()
	if bounds.size == Vector3.ZERO:
		return {}
	var flat := direction.normalized()
	var hit: Variant = bounds.intersects_ray(origin, flat)
	if hit == null:
		return {}
	var point: Vector3 = hit
	if origin.distance_to(point) > reach:
		return {}
	return {"collider": self, "position": point, "normal": -flat}


func _visual_bounds() -> AABB:
	var mesh := _base if _base != null else _body_mesh
	if mesh == null or mesh.mesh == null:
		return AABB()
	return mesh.global_transform * mesh.get_aabb()


func _build_tree() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.23
	trunk.bottom_radius = 0.23
	trunk.height = 2.0
	trunk.material = _material(Color("785a40"))
	_body_mesh = _add_mesh(trunk, Vector3(0, 1, 0))
	var shape := CylinderShape3D.new()
	shape.radius = 0.23
	shape.height = 2.0
	_add_collision(shape, Vector3(0, 1, 0))
	var canopy := SphereMesh.new()
	canopy.radius = 0.85
	canopy.height = 1.7
	canopy.material = _material(Color("496e49"))
	_active_details.append(_add_mesh(canopy, Vector3(0, 2.85, 0)))


func _build_rock(iron: bool) -> void:
	var size := Vector3(1.05, 0.95, 0.85)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(Color("8f735e") if iron else Color("8c969d"))
	_body_mesh = _add_mesh(mesh, Vector3(0, size.y * 0.5, 0))
	var shape := BoxShape3D.new()
	shape.size = size
	_add_collision(shape, Vector3(0, size.y * 0.5, 0))
	if iron:
		for offset: Vector3 in [Vector3(-0.2, 0.65, 0.43), Vector3(0.25, 0.33, 0.43)]:
			var vein := BoxMesh.new()
			vein.size = Vector3(0.22, 0.14, 0.025)
			vein.material = _material(Color("bd8a52"))
			_active_details.append(_add_mesh(vein, offset))


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


func _add_mesh(mesh: Mesh, offset: Vector3) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = offset
	add_child(visual)
	return visual


func _add_collision(shape: Shape3D, offset: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = offset
	add_child(collision)


# The lab advances all deposits even when the player releases mouse capture.
func advance(delta: float) -> void:
	if deposit.advance(delta):
		restore_fragments()
		refresh_visual()


func refresh_visual() -> void:
	var depleted := deposit.is_depleted()
	for index in _fragments.size():
		_fragments[index].visible = not depleted and not _detached.has(index)
	if _label != null:
		_label.text = _display_name + " — Épuisé" if depleted else _display_name
	if _body_mesh != null:
		_body_mesh.material_override = _depleted_material if depleted else null
	for detail: MeshInstance3D in _active_details:
		detail.visible = not depleted
	_rebuild_debug()


# Structural debug overlay: cell ids, base anchors, active support links,
# destroyed cells, cells detected as unsupported and the real collision shapes.
func set_debug_draw(enabled: bool) -> void:
	debug_draw = enabled
	refresh_visual()


func _rebuild_debug() -> void:
	if _debug_root != null:
		_debug_root.queue_free()
		_debug_root = null
	if not debug_draw or _fragments.is_empty():
		return
	_debug_root = Node3D.new()
	_debug_root.name = "StructuralDebug"
	add_child(_debug_root)
	var loose: Dictionary = {}
	for index in _unsupported_cells():
		loose[index] = true
	for index in _fragments.size():
		var centre: Vector3 = _cell_pivots.get(index, Vector3.ZERO)
		_add_debug_label(index, centre, loose.has(index))
		if _detached.has(index):
			_add_debug_line(centre, centre + Vector3.UP * 0.25, Color("c0466a"))
			continue
		if _anchored[index]:
			_add_debug_line(centre, centre + Vector3.DOWN * 0.45, Color("63d297"))
		for holder: int in _support_links[index]:
			_add_debug_line(centre, (_cell_pivots.get(holder, Vector3.ZERO) as Vector3),
				Color("6fb6ff"))
		if loose.has(index):
			_add_debug_line(centre, centre + Vector3.UP * 0.55, Color("ff8f4d"))
	for shape: Variant in _cell_shapes.values():
		var collision := shape as CollisionShape3D
		if collision == null or collision.shape == null:
			continue
		var wire := MeshInstance3D.new()
		wire.mesh = collision.shape.get_debug_mesh()
		wire.position = collision.position
		wire.material_override = _wire_material()
		_debug_root.add_child(wire)


func _add_debug_label(index: int, centre: Vector3, loose: bool) -> void:
	var label := Label3D.new()
	label.text = str(_fragments[index].name)
	label.position = centre + Vector3.UP * 0.14
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.0025
	label.modulate = Color("ff8f4d") if loose \
		else (Color("63d297") if _anchored[index] else Color("e8e8e8"))
	_debug_root.add_child(label)


func _add_debug_line(from: Vector3, to: Vector3, color: Color) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _debug_material(color)
	_debug_root.add_child(instance)


func _debug_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = color
	return material


func _wire_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("4d7fd6")
	return material
