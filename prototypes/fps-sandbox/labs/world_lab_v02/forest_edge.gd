extends RefCounted

## V0.5.1 "La lisière du relais": adds twenty harvestable pines along the trail
## edge, a layered procedural undergrowth (ferns, grass, sedge, woodland herbs)
## and a closer, slightly cooler lighting grade. Visual only: no terrain data,
## collision or quality-setting change. Solo V0.5.1 only; V0.5, V0.4.1, sandbox
## and network keep their previous presentation.

const Opening = preload("first_playable_region.gd")
const TimberPlan = preload("first_playable_timber.gd")
const PINS := [
	Vector2(-6, 2), Vector2(-12, -4), Vector2(-7, 7), Vector2(-3, 10),
	Vector2(2, 15), Vector2(4, 21), Vector2(-1, 20), Vector2(9, 24),
	Vector2(16, 28), Vector2(21, 28), Vector2(14, -3), Vector2(5, -4),
	Vector2(22, 6), Vector2(19, -2), Vector2(27, 6), Vector2(25, 13),
	Vector2(31, 18), Vector2(36, 8), Vector2(26, 1), Vector2(0, -7)
]
const TILE := 24.0
const GROW_RADIUS := 68.0
const GROUND_SINK := 0.04
const FERN := 0
const GRASS := 1
const SEDGE := 2
const HERB := 3
const STRATA := 4
const STRATUM_RANGES: Array[float] = [46.0, 38.0, 34.0, 30.0]
const STRATUM_SCALES: Array[Vector2] = [
	Vector2(0.72, 1.38), Vector2(0.70, 1.35), Vector2(0.70, 1.30), Vector2(0.70, 1.25)]
# Per-tree candidate counts: ferns hug trunk shade, grass and sedge spread out.
const TREE_FERNS := 8
const TREE_GRASS := 18
const TREE_SEDGE := 11
const TREE_HERBS := 7
const MEADOW_PATCHES := 130
const MEADOW_RADIUS := 62.0
const AABB_MARGIN := 1.5
const UP := Vector3.UP


static func enabled() -> bool:
	return Opening.enabled() and not OS.get_cmdline_user_args().has("--v05-opening")


# Append only, keeping all existing timber stock IDs stable.
static func add_trees(rows: Array, origin: Vector3, sample: Callable) -> bool:
	var extra := []
	for i in PINS.size():
		var p: Vector2 = PINS[i]
		var at := origin + Vector3(p.x, 0, p.y)
		at.y = float(sample.call(at))
		if not at.is_finite():
			push_error("Missing forest terrain at %s" % p)
			return false
		extra.append({"kind": "timber", "id": "edge_pine_%02d" % i,
			"tree_contract": TimberPlan.CONTRACTS[[1, 0, 2, 1, 2, 0, 1][i % 7]],
			"position": [at.x, at.y, at.z], "rotation_y_deg": fmod(i * 137.5, 360.0),
			"scale": 1.0})
	rows.append_array(extra)
	return true


static func lighting(world: WorldEnvironment, sun: DirectionalLight3D, fill: DirectionalLight3D) -> void:
	var env := world.environment.duplicate() as Environment
	world.environment = env
	env.ambient_light_energy = 0.69
	env.fog_density = 0.0025
	env.fog_light_color = Color("b4c3c8")
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.87
	env.adjustment_contrast = 1.04
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		env.ssao_enabled = true
		env.ssao_radius = 1.15
		env.ssao_intensity = 1.2
	sun.light_energy = 1.25
	sun.light_color = Color("fff1da")
	fill.light_energy = 0.20


static func _reserved(p: Vector2) -> bool:
	var end := Vector2(16, 16)
	if p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2.ZERO, end)) < 2.8:
		return true
	if p.distance_to(Geometry2D.get_closest_point_to_segment(p, end, Vector2(38, 32))) < 3.2:
		return true
	if p.distance_to(Vector2(38, 32)) < 13.0:
		return true
	# Refuge footprint and its doorstep stay clear of undergrowth.
	if absf(p.x - 50.0) < 4.0 and absf(p.y - 36.0) < 3.3:
		return true
	for group: Array in Opening.POINTS.values():
		for drop: Vector2 in group:
			if p.distance_squared_to(drop) < 2.25:
				return true
	return false


static func grow(parent: Node3D, origin: Vector3, sample: Callable, rows: Array,
		probe := Callable()) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 51019
	var anchors: Array[Vector2] = []
	for row: Dictionary in rows:
		if not str(row.get("kind", "")) in ["pine", "timber"]:
			continue
		var v: Array = row.position
		var p := Vector2(float(v[0]) - origin.x, float(v[2]) - origin.z)
		if p.length() < GROW_RADIUS:
			anchors.append(p)
	var cells := {}
	for center: Vector2 in anchors:
		_scatter_around_tree(rng, cells, center, origin, sample)
	_scatter_meadows(rng, cells, origin, sample)
	var mat := ShaderMaterial.new()
	mat.shader = preload("forest_edge.gdshader")
	var forms: Array[ArrayMesh] = []
	for kind in STRATA:
		forms.append(_plant(kind))
	var total := 0
	for key: Vector3i in cells:
		total += _build_batch(parent, key, cells[key], forms[key.y], mat, probe)
	return total


# --- Placement --------------------------------------------------------------

static func _scatter_around_tree(rng: RandomNumberGenerator, cells: Dictionary,
		center: Vector2, origin: Vector3, sample: Callable) -> void:
	for i in TREE_FERNS:
		_place_radial(rng, cells, FERN, center, 1.25, 4.4, origin, sample)
	for i in TREE_GRASS:
		_place_radial(rng, cells, GRASS, center, 1.6, 6.6, origin, sample)
	for i in TREE_SEDGE:
		_place_radial(rng, cells, SEDGE, center, 1.4, 6.2, origin, sample)
	for i in TREE_HERBS:
		_place_radial(rng, cells, HERB, center, 1.3, 5.0, origin, sample)


static func _place_radial(rng: RandomNumberGenerator, cells: Dictionary, kind: int,
		center: Vector2, near: float, far: float, origin: Vector3, sample: Callable) -> void:
	var angle := rng.randf() * TAU
	var radius := sqrt(rng.randf_range(near * near, far * far))
	_try_plant(rng, cells, kind, center + Vector2.from_angle(angle) * radius, origin, sample)


# Open-ground clumps break the rings around trunks into a natural mosaic.
static func _scatter_meadows(rng: RandomNumberGenerator, cells: Dictionary,
		origin: Vector3, sample: Callable) -> void:
	for patch in MEADOW_PATCHES:
		var center := Vector2.from_angle(rng.randf() * TAU) * (MEADOW_RADIUS * sqrt(rng.randf()))
		var roll := rng.randf()
		var kind := GRASS if roll < 0.44 else (SEDGE if roll < 0.68 else (FERN if roll < 0.84 else HERB))
		for member in rng.randi_range(4, 8):
			var member_kind := kind if rng.randf() < 0.78 else rng.randi_range(0, STRATA - 1)
			var p := center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.6, 3.0)
			_try_plant(rng, cells, member_kind, p, origin, sample)


static func _try_plant(rng: RandomNumberGenerator, cells: Dictionary, kind: int,
		p: Vector2, origin: Vector3, sample: Callable) -> bool:
	if _reserved(p):
		return false
	var pos := origin + Vector3(p.x, 0, p.y)
	pos.y = float(sample.call(pos)) - GROUND_SINK
	if not pos.is_finite():
		return false
	var key := Vector3i(floori(pos.x / TILE), kind, floori(pos.z / TILE))
	if not cells.has(key):
		cells[key] = []
	var scale_range: Vector2 = STRATUM_SCALES[kind]
	var size := rng.randf_range(scale_range.x, scale_range.y)
	(cells[key] as Array).append(Transform3D(Basis(UP, rng.randf() * TAU).scaled(Vector3.ONE * size), pos))
	return true


static func _build_batch(parent: Node3D, key: Vector3i, transforms: Array, mesh: ArrayMesh,
		mat: ShaderMaterial, probe: Callable) -> int:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	var base := Vector3((key.x + 0.5) * TILE, 0, (key.z + 0.5) * TILE)
	var mesh_box := mesh.get_aabb()
	var bounds := AABB()
	var originals: Array = []
	var roots := PackedVector2Array()
	roots.resize(transforms.size())
	for i in transforms.size():
		var local: Transform3D = transforms[i]
		var world_origin := local.origin
		local.origin -= base
		originals.append(local)
		roots[i] = Vector2(world_origin.x, world_origin.z)
		if probe.is_valid():
			probe.call(base + local.origin)
		batch.set_instance_transform(i, local)
		var box := local * mesh_box
		bounds = box if i == 0 else bounds.merge(box)
	var field := MultiMeshInstance3D.new()
	field.position = base
	field.multimesh = batch
	field.material_override = mat
	field.custom_aabb = bounds.grow(AABB_MARGIN)
	field.extra_cull_margin = 0.25
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	field.visibility_range_end = STRATUM_RANGES[key.y]
	field.visibility_range_end_margin = 6.0
	field.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	# Project physics interpolation would smear cover hiding/restoring over
	# several frames; these instances only ever change on a construction step.
	field.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	field.set_meta("cover_local", originals)
	field.set_meta("cover_roots", roots)
	field.set_meta("cover_hidden", PackedByteArray())
	parent.add_child(field)
	return transforms.size()


# --- Cover under constructions ----------------------------------------------

# Footprints come from the construction state: {center, axis_x, axis_z, half}.
# Hidden instances collapse to zero scale and come back unchanged on dismantle.
static func reconcile_cover(floor_root: Node3D, footprints: Array) -> int:
	var suppressed := 0
	for node: Node in floor_root.get_children():
		var field := node as MultiMeshInstance3D
		if field == null or not field.has_meta("cover_roots"):
			continue
		var roots: PackedVector2Array = field.get_meta("cover_roots")
		var originals: Array = field.get_meta("cover_local")
		var hidden: PackedByteArray = field.get_meta("cover_hidden")
		if hidden.size() != roots.size():
			hidden.resize(roots.size())
		var batch := field.multimesh
		for i in roots.size():
			var covered := _inside_any(roots[i], footprints)
			if covered == (hidden[i] == 1):
				continue
			hidden[i] = 1 if covered else 0
			var pose: Transform3D = originals[i]
			if covered:
				pose.basis = Basis().scaled(Vector3.ZERO)
			batch.set_instance_transform(i, pose)
		field.set_meta("cover_hidden", hidden)
		for flag in hidden:
			suppressed += int(flag)
	return suppressed


static func _inside_any(point: Vector2, footprints: Array) -> bool:
	for footprint: Dictionary in footprints:
		var offset: Vector2 = point - (footprint["center"] as Vector2)
		var half: Vector2 = footprint["half"]
		if absf(offset.dot(footprint["axis_x"])) <= half.x \
				and absf(offset.dot(footprint["axis_z"])) <= half.y:
			return true
	return false


# --- Procedural plants ------------------------------------------------------

static func _plant(kind: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# VS01: real Poly Haven ferns now carry the fern silhouette in Vs01GroundCover.
	# The old procedural broad fronds read as plastic flags on screenshots, so
	# this shared cover layer becomes fine woodland grass, sedge and low tufts.
	match kind:
		FERN:
			_build_blades(st, 16, 0.42, 0.24, 0.62, 0.009, Color("1d2916"),
				Color("354626"), Color("5b6235"), 3)
		GRASS:
			_build_blades(st, 18, 0.34, 0.16, 0.16, 0.011, Color("252b15"),
				Color("494b25"), Color("736d41"), 3)
		SEDGE:
			_build_blades(st, 11, 0.19, 0.09, 0.50, 0.009, Color("282416"),
				Color("4c4127"), Color("6f6039"), 2)
		_:
			_build_blades(st, 9, 0.24, 0.20, 0.55, 0.008, Color("20291a"),
				Color("3e4a2c"), Color("64603a"), 2)
	return st.commit()


static func _vert(st: SurfaceTool, p: Vector3, c: Color, n: Vector3) -> void:
	st.set_normal(n.normalized())
	st.set_color(c)
	st.add_vertex(p)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color, n: Vector3) -> void:
	_vert(st, a, ca, n)
	_vert(st, b, cb, n)
	_vert(st, c, cc, n)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ca: Color, cb: Color, cc: Color, cd: Color, n: Vector3) -> void:
	_tri(st, a, b, c, ca, cb, cc, n)
	_tri(st, a, c, d, ca, cc, cd, n)


static func _with_wind(c: Color, wind: float) -> Color:
	return Color(c.r, c.g, c.b, wind)


# Arching fronds: curved rachis plus rows of swept pinnae tapering to the tip.
static func _build_fern(st: SurfaceTool) -> void:
	const FRONDS := 10
	const STEPS := 8
	var root := Color("1b2915")
	var mid := Color("365023")
	var lit := Color("668338")
	for i in FRONDS:
		var azimuth := TAU * i / float(FRONDS) + 0.42 * sin(5.3 * i + 0.6)
		var d := Vector3(cos(azimuth), 0.0, sin(azimuth))
		var side := UP.cross(d)
		var length := 0.82 + 0.17 * sin(3.1 * i + 0.7) + 0.07 * sin(7.7 * i)
		var reach := 0.94 * length
		var dry := clampf(0.5 + 0.5 * sin(4.2 * i + 1.9), 0.0, 1.0)
		var frond_lit := lit.lerp(Color("8c8547"), dry * 0.40)
		var points: Array[Vector3] = []
		var weights: Array[float] = []
		for k in STEPS + 1:
			var t := k / float(STEPS)
			var along := reach * t
			var height := length * (1.62 * t - 1.22 * t * t)
			points.append(d * along + UP * height)
			weights.append(pow(t, 1.22))
		for k in STEPS:
			var t0 := k / float(STEPS)
			var t1 := (k + 1) / float(STEPS)
			var w0 := 0.013 * (1.0 - t0 * 0.84) * (0.55 + 0.45 * length)
			var w1 := 0.013 * (1.0 - t1 * 0.84) * (0.55 + 0.45 * length)
			var n := (UP * 0.8 + d * 0.2)
			_quad(st, points[k] - side * w0, points[k + 1] - side * w1,
				points[k + 1] + side * w1, points[k] + side * w0,
				_with_wind(root.lerp(mid, t0), weights[k]),
				_with_wind(root.lerp(mid, t1), weights[k + 1]),
				_with_wind(root.lerp(mid, t1), weights[k + 1]),
				_with_wind(root.lerp(mid, t0), weights[k]), n)
			var next_base: Vector3 = points[k + 1] if k + 1 < STEPS else d * reach \
				+ UP * (length * 0.40)
			for s: float in [-1.0, 1.0]:
				var pinna := length * (0.30 * pow(1.0 - t0, 0.80) + 0.030)
				var out := (side * s * 0.95 + (d * 0.90 + UP * 0.36).normalized() * 0.40).normalized()
				var base: Vector3 = points[k]
				var bulge := base + out * pinna * 0.42 + side * s * pinna * 0.06 + UP * pinna * 0.07
				var tip := base + out * pinna + UP * pinna * 0.04 - UP * pinna * pinna * 0.30
				var leaf_n := (UP * 0.78 + out * 0.30).normalized()
				var base_color := root.lerp(mid, 0.35 + 0.65 * t0)
				var tip_color := mid.lerp(frond_lit, 0.35 + 0.65 * t0)
				var wind_base := weights[k] + 0.02
				var wind_tip := weights[k] + 0.09
				_tri(st, base, bulge, tip, _with_wind(base_color, wind_base),
					_with_wind(base_color.lerp(tip_color, 0.55), wind_tip),
					_with_wind(tip_color, wind_tip), leaf_n)
				_tri(st, base, tip, next_base, _with_wind(base_color, wind_base),
					_with_wind(tip_color, wind_tip),
					_with_wind(base_color.lerp(mid, 0.5), weights[k + 1]), leaf_n)


# Slender tapered blades curved outward; section count 2..3 keeps tips cheap.
static func _build_blades(st: SurfaceTool, count: int, base_height: float, spread: float,
		lean: float, half_width: float, root: Color, mid: Color, tip: Color, sections: int) -> void:
	for i in count:
		var azimuth := i * 2.399963 + 0.25 * sin(i * 1.7)
		var d := Vector3(cos(azimuth), 0.0, sin(azimuth))
		var side := UP.cross(d)
		var origin := d * (0.035 + spread * sqrt((i + 0.5) / count))
		var height := base_height + 0.16 * sin(2.3 * i + 1.1) + 0.05 * sin(5.9 * i)
		var bend := lean * (0.75 + 0.45 * sin(1.9 * i + 0.3))
		var dry := clampf(0.5 + 0.5 * sin(2.1 * i + 0.4), 0.0, 1.0)
		var blade_tip := tip.lerp(Color("8e8250"), dry * 0.45)
		var width := half_width * (0.8 + 0.4 * absf(sin(3.7 * i)))
		var n := (UP * 0.85 + d * 0.30).normalized()
		var points: Array[Vector3] = []
		var widths: Array[float] = []
		var weights: Array[float] = []
		for k in sections + 1:
			var t := k / float(sections)
			var extra := 0.22 * t * t if k == sections else 0.0
			points.append(origin + d * (bend * height * pow(t, 1.7)) \
				+ UP * (height * (maxf(t, 0.0) - extra)))
			widths.append(width * pow(1.0 - t, 0.72))
			weights.append(pow(t, 1.30))
		for k in sections:
			var t0 := k / float(sections)
			var t1 := (k + 1) / float(sections)
			var c0 := root.lerp(mid, minf(t0 * 1.8, 1.0))
			var c1 := root.lerp(mid, minf(t1 * 1.8, 1.0))
			_quad(st, points[k] - side * widths[k], points[k + 1] - side * widths[k + 1],
				points[k + 1] + side * widths[k + 1], points[k] + side * widths[k],
				_with_wind(c0, weights[k]), _with_wind(c1, weights[k + 1]),
				_with_wind(c1, weights[k + 1]), _with_wind(c0, weights[k]), n)
		var tip_color := mid.lerp(blade_tip, 0.85)
		_tri(st, points[sections] - side * widths[sections],
			points[sections] + side * widths[sections],
			points[sections] + UP * height * 0.14 + d * bend * height * 0.05,
			_with_wind(mid, weights[sections]), _with_wind(mid, weights[sections]),
			_with_wind(tip_color, 1.0), n)


# Low broad-leaved woodland herb: cheap diamond leaves laid flat around the root.
static func _build_herb(st: SurfaceTool) -> void:
	const LEAVES := 7
	var root := Color("202a18")
	var mid := Color("3c4f28")
	var tip := Color("5e6a37")
	for i in LEAVES:
		var azimuth := TAU * i / float(LEAVES) + 0.45 * sin(3.3 * i + 0.2)
		var d := Vector3(cos(azimuth), 0.0, sin(azimuth))
		var side := UP.cross(d)
		var length := 0.20 + 0.06 * sin(2.7 * i + 0.8) + 0.025 * sin(6.1 * i)
		var base := d * 0.03 + UP * 0.015
		var late := clampf(0.5 + 0.5 * sin(1.6 * i + 0.9), 0.0, 1.0)
		var arch := length * (0.22 + 0.24 * sin(2.2 * i + 0.5))
		var wide := length * 0.30 * (0.85 + 0.3 * late)
		var left := base + d * length * 0.48 + side * wide + UP * arch
		var right := base + d * length * 0.48 - side * wide + UP * arch
		var end := base + d * length + UP * (arch * 0.18)
		var n := (UP * 0.85 + d * 0.25).normalized()
		var leaf_mid := mid.lerp(Color("7b7444"), late * 0.35)
		_tri(st, base, left, end, _with_wind(root, 0.0), _with_wind(leaf_mid, 0.25),
			_with_wind(tip, 0.65), n)
		_tri(st, base, end, right, _with_wind(root, 0.0), _with_wind(tip, 0.65),
			_with_wind(leaf_mid, 0.25), n)
