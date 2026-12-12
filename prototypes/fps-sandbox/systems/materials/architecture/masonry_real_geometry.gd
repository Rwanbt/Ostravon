extends RefCounted
## Review-only combined masonry mesh. Local X centered, Y floor-up, +Z front.
## UVs are in metres (native candidate uv1_scale = 1/1.6); V increases down.
## Default brick faces crop to their bond cell. Optional plain clay uses
## metric local face coordinates and independent per-brick sample phases.
## No collision: the caller retains or creates the structural wall collision.

const PITCH_X := 0.20
const PITCH_Y := 0.08
const TILE_METERS := 1.6
const PLAIN_CLAY_TILE_M := 0.4
const HALF_GAP := 0.006
const MORTAR_RECESS := 0.006
const EDGE_VARIATION := 0.002
const FRONT_VARIATION := 0.001
const BEVEL_MIN := 0.002
const BEVEL_MAX := 0.005
# Vertex COLOR is quantized to UNORM8 by ArrayMesh. Encode the full
# desired tint range below 1 and restore gain in the consuming material.
const TINT_GAIN := 1.10
const RETURN_RECESS := 0.0015
const SAFE_HALF_U := 0.070
const SAFE_HALF_V := 0.018
const MAX_BRICKS := 4096
const EPS := 0.00001

static func _aligned(value: float, pitch: float) -> bool:
	return absf(value - roundf(value / pitch) * pitch) < EPS

static func _valid(width: float, height: float, thickness: float, opening: Rect2) -> bool:
	if not is_finite(width) or not is_finite(height) or not is_finite(thickness):
		return false
	if width < PITCH_X or height < PITCH_Y or thickness < 0.08 or thickness > 0.60:
		return false
	if width > 24.0 or height > 12.0 or not _aligned(width, PITCH_X * 0.5) or not _aligned(height, PITCH_Y):
		return false
	if (ceili(width / PITCH_X) + 1) * roundi(height / PITCH_Y) > MAX_BRICKS:
		return false
	if opening == Rect2():
		return true
	if not opening.position.is_finite() or not opening.size.is_finite():
		return false
	return opening.size.x >= PITCH_X and opening.size.y >= PITCH_Y \
		and opening.position.x >= -width * 0.5 + PITCH_X * 0.5 - EPS \
		and opening.end.x <= width * 0.5 - PITCH_X * 0.5 + EPS \
		and opening.position.y >= PITCH_Y - EPS and opening.end.y <= height - PITCH_Y + EPS \
		and _aligned(opening.position.x + width * 0.5, PITCH_X * 0.5) \
		and _aligned(opening.end.x + width * 0.5, PITCH_X * 0.5) \
		and _aligned(opening.position.y, PITCH_Y) and _aligned(opening.end.y, PITCH_Y)

## Returns null for invalid dimensions/opening/material. Opening is in wall-local XY.
static func build(width: float, height: float, brick_material: Material,
		mortar_material: Material = null, opening: Rect2 = Rect2(),
		thickness: float = 0.20, seed: int = 17322, aged: bool = false,
		plain_clay: bool = false, clay_chromatic: bool = false) -> Node3D:
	if brick_material == null or not _valid(width, height, thickness, opening):
		return null
	var bricks := SurfaceTool.new()
	bricks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mortar := SurfaceTool.new()
	mortar.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	var aged_triangle_counts := PackedInt32Array()
	var chipped_count := 0
	var course_count := roundi(height / PITCH_Y)
	var open := opening != Rect2()
	# Coordinate conversion: u is from left edge; v is from top edge, as PNG.
	var cut := Rect2(opening.position.x + width * 0.5, height - opening.end.y,
		opening.size.x, opening.size.y)
	for row: int in course_count:
		var v0 := row * PITCH_Y
		var v1 := v0 + PITCH_Y
		var stagger := (row % 2) * PITCH_X * 0.5
		var intervals: Array[Vector2] = [Vector2(0, width)]
		if open and v0 >= cut.position.y - EPS and v1 <= cut.end.y + EPS:
			intervals = [Vector2(0, cut.position.x), Vector2(cut.end.x, width)]
		for col: int in range(-1, ceili(width / PITCH_X) + 1):
			var u0 := col * PITCH_X - stagger
			var u1 := u0 + PITCH_X
			var rng := RandomNumberGenerator.new()
			rng.seed = seed + row * 1000003 + (col + 2) * 7919
			var front := rng.randf_range(-FRONT_VARIATION, FRONT_VARIATION)
			# Four independent edge setbacks and chamfer widths break the
			# identical joint grid without adding triangles or crossing cells.
			var gap := Vector4(
				HALF_GAP + rng.randf_range(-EDGE_VARIATION, EDGE_VARIATION),
				HALF_GAP + rng.randf_range(-EDGE_VARIATION, EDGE_VARIATION),
				HALF_GAP + rng.randf_range(-EDGE_VARIATION, EDGE_VARIATION),
				HALF_GAP + rng.randf_range(-EDGE_VARIATION, EDGE_VARIATION))
			var bevel := Vector4(
				rng.randf_range(BEVEL_MIN, BEVEL_MAX),
				rng.randf_range(BEVEL_MIN, BEVEL_MAX),
				rng.randf_range(BEVEL_MIN, BEVEL_MAX),
				rng.randf_range(BEVEL_MIN, BEVEL_MAX))
			var tint := rng.randf_range(0.82, TINT_GAIN) / TINT_GAIN
			if aged:
				tint = kiln_tint(row, col, seed) / TINT_GAIN
			var color := Color(tint, tint, tint, 1.0)
			if plain_clay and clay_chromatic:
				color = clay_kiln_color(row,col,seed)
			var phase := plain_clay_phase(row,col,seed) if plain_clay else Vector2.ZERO
			for interval: Vector2 in intervals:
				var left := maxf(u0, interval.x)
				var right := minf(u1, interval.y)
				if right - left < EPS:
					continue
				# Reserve joints only at real cell boundaries, not at cut faces.
				if absf(left - u0) < EPS:
					left += gap.x
				if absf(right - u1) < EPS:
					right -= gap.z
				if right - left < 0.012:
					continue
				var bounds := Rect2(left, v0 + gap.y, right-left, PITCH_Y-gap.y-gap.w)
				var center := Vector2(u0+PITCH_X*0.5, v0+PITCH_Y*0.5)
				var chips := Vector4.ZERO
				# Full blocks only: keep deliberate cut edges at wall ends
				# and opening jambs intact. A separate seed preserves R1.
				if aged and bounds.size.x >= 0.17:
					chips = _corner_chips(row,col,seed)
				if chips != Vector4.ZERO:
					var triangles := _aged_brick(bricks,bounds,center,width,height,thickness,front,bevel,color,chips,plain_clay,phase)
					aged_triangle_counts.append(triangles)
					chipped_count += 1
				else:
					_brick(bricks, bounds, center,width,height,thickness,front,bevel,color,plain_clay,phase)
					if aged:
						aged_triangle_counts.append(28)
				count += 1
	# Solid mortar backing, with a true through opening. It is recessed on both faces.
	# Recess exposed backing returns too: clipped brick and mortar faces must
	# not be coplanar at the jambs or exterior wall ends.
	var core := Rect2(0,0,width,height).grow(-RETURN_RECESS)
	if open:
		var gap := cut.grow(RETURN_RECESS)
		_backing(mortar, Rect2(core.position,Vector2(core.size.x,gap.position.y-core.position.y)), width,height,thickness)
		_backing(mortar, Rect2(core.position.x,gap.end.y,core.size.x,core.end.y-gap.end.y), width,height,thickness)
		_backing(mortar, Rect2(core.position.x,gap.position.y,gap.position.x-core.position.x,gap.size.y), width,height,thickness)
		_backing(mortar, Rect2(gap.end.x,gap.position.y,core.end.x-gap.end.x,gap.size.y), width,height,thickness)
	else:
		_backing(mortar, core,width,height,thickness)
	bricks.generate_tangents()
	mortar.generate_tangents()
	var wall := Node3D.new()
	wall.name = "RealMasonry"
	var brick_instance := MeshInstance3D.new()
	brick_instance.name = "Bricks"
	brick_instance.mesh = bricks.commit()
	# Never mutate the caller's shared native material. For shaders, COLOR is optional.
	if brick_material is BaseMaterial3D:
		var native := brick_material.duplicate() as BaseMaterial3D
		native.vertex_color_use_as_albedo = true
		var base_color := native.albedo_color
		native.albedo_color = Color(base_color.r*TINT_GAIN, base_color.g*TINT_GAIN,
			base_color.b*TINT_GAIN, base_color.a)
		brick_instance.material_override = native
	else:
		brick_instance.material_override = brick_material
	wall.add_child(brick_instance)
	var mortar_instance := MeshInstance3D.new()
	mortar_instance.name = "Mortar"
	mortar_instance.mesh = mortar.commit()
	if mortar_material == null:
		var fallback := StandardMaterial3D.new()
		# Median RGB of the selected candidate mortar core, approximate display tone.
		fallback.albedo_color = Color8(82,78,71)
		fallback.roughness = 0.94
		mortar_instance.material_override = fallback
	else:
		mortar_instance.material_override = mortar_material
	wall.add_child(mortar_instance)
	wall.set_meta("brick_count", count)
	wall.set_meta("brick_tint_gain", TINT_GAIN)
	wall.set_meta("opening", opening)
	if plain_clay:
		wall.set_meta("plain_clay_tile_m",PLAIN_CLAY_TILE_M)
		if clay_chromatic:
			wall.set_meta("clay_chromatic",true)
	if aged:
		wall.set_meta("aged_triangle_counts",aged_triangle_counts)
		wall.set_meta("chipped_count",chipped_count)
	return wall

## Low-frequency kiln batch variation with a small independent component.
## Smooth interpolation across groups of four courses and five bricks.
static func _kiln_sample(row: int, col: int, seed: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + row*12820163 + col*486187739 + 83177
	return rng.randf_range(-1.0,1.0)

static func kiln_tint(row: int, col: int, seed: int) -> float:
	var p := Vector2(float(col)/5.0,float(row)/4.0)
	var ix := floori(p.x)
	var iy := floori(p.y)
	var f := p-Vector2(ix,iy)
	f = f*f*(Vector2(3.0,3.0)-2.0*f)
	var a := lerpf(_kiln_sample(iy,ix,seed),_kiln_sample(iy,ix+1,seed),f.x)
	var b := lerpf(_kiln_sample(iy+1,ix,seed),_kiln_sample(iy+1,ix+1,seed),f.x)
	return clampf(0.965 + 0.10*lerpf(a,b,f.y) + 0.025*_kiln_sample(row,col,seed+941),0.84,1.09)

## Encoded linear multiplier, decoded by the existing TINT_GAIN contract.
## Separate kiln batch and block streams vary pigment and intensity without
## changing the random sequences used by geometry, chips or UV phases.
static func _clay_batch(row: int,col: int,seed: int) -> float:
	var p := Vector2(float(col)/5.0,float(row)/4.0)
	var ix := floori(p.x)
	var iy := floori(p.y)
	var f := p-Vector2(ix,iy)
	f = f*f*(Vector2(3.0,3.0)-2.0*f)
	var a := lerpf(_kiln_sample(iy,ix,seed),_kiln_sample(iy,ix+1,seed),f.x)
	var b := lerpf(_kiln_sample(iy+1,ix,seed),_kiln_sample(iy+1,ix+1,seed),f.x)
	return lerpf(a,b,f.y)

static func clay_kiln_color(row: int,col: int,seed: int) -> Color:
	var intensity := clampf(0.965+0.075*_clay_batch(row,col,seed+17331) \
		+0.045*_kiln_sample(row,col,seed+45971),0.86,1.055)
	var warmth := 0.038*_clay_batch(row,col,seed+81347)+0.012*_kiln_sample(row,col,seed+11939)
	# Near-luminance-neutral warm/cool shift; no new saturated pigment.
	# Clamp to positive, modest multipliers before UNORM8 encoding.
	var rgb := (Vector3.ONE*intensity+Vector3(1.0,-0.18,-1.15)*warmth).clamp(
		Vector3.ONE*0.80,Vector3.ONE*TINT_GAIN)/TINT_GAIN
	return Color(rgb.x,rgb.y,rgb.z,1.0)

static func _corner_chips(row: int,col: int,seed: int) -> Vector4:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + row*32452843 + (col+2)*49979687 + 7151
	var chance := rng.randf()
	var cuts := Vector4.ZERO
	if chance < 0.20:
		var corner := rng.randi_range(0,3)
		cuts[corner] = rng.randf_range(0.005,0.011)
		if chance < 0.025:
			cuts[(corner+2)%4] = rng.randf_range(0.004,0.008)
	return cuts

## UV affine crop in the original cell, preserving its phase and brick identity.
## The selected 2K mask is solid at ±.075/.022 m for all 160 cells;
## this smaller ±.070/.018 m rectangle leaves a 5/4 mm sampling margin.
static func clay_uv(point: Vector2, center: Vector2) -> Vector2:
	return center + Vector2(clampf((point.x-center.x)/(PITCH_X*0.5),-1,1)*SAFE_HALF_U,
		clampf((point.y-center.y)/(PITCH_Y*0.5),-1,1)*SAFE_HALF_V)

## Independent random stream: opting in never changes the brick geometry or tint.
## A split/cut cell retains its phase. Translation only; no UV rotation or scaling.
static func plain_clay_phase(row: int,col: int,seed: int) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + row*73856093 + (col+2)*19349663 + 83492791
	return Vector2(rng.randf(),rng.randf())*PLAIN_CLAY_TILE_M

static func _plain_face_uv(points: Array[Vector3],center: Vector2,width: float,height: float,
		phase: Vector2,cap: bool) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var origin := Vector3(center.x-width*0.5,height-center.y,0.0)
	var axis_u := Vector3.RIGHT
	var axis_v := Vector3.DOWN
	if not cap:
		# Orthonormal plane of the actual side/chamfer, including diagonal
		# chips. Real thickness has real UV extent, unlike the atlas crop.
		axis_u = (points[1]-points[0]).normalized()
		var edge := points[3]-points[0]
		axis_v = (edge-axis_u*edge.dot(axis_u)).normalized()
	for p: Vector3 in points:
		var local := p-origin
		result.append(Vector2(local.dot(axis_u),local.dot(axis_v))+phase)
	return result

static func _ring(bounds: Rect2, z: float, width: float, height: float) -> Array[Vector3]:
	return [Vector3(bounds.position.x-width*0.5,height-bounds.end.y,z),
		Vector3(bounds.end.x-width*0.5,height-bounds.end.y,z),
		Vector3(bounds.end.x-width*0.5,height-bounds.position.y,z),
		Vector3(bounds.position.x-width*0.5,height-bounds.position.y,z)]

static func _uv_ring(points: Array[Vector3], center: Vector2, width: float, height: float) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for p: Vector3 in points:
		result.append(clay_uv(Vector2(p.x+width*0.5,height-p.y),center))
	return result

static func _brick(surface: SurfaceTool, bounds: Rect2, center: Vector2,
		width: float, height: float, thickness: float, front: float, bevel: Vector4, color: Color,
		plain_clay: bool, phase: Vector2) -> void:
	# Bevels differ by edge in XY; a common Z transition keeps each quad
	# planar and retains the original topology, including cut half bricks.
	var inner := Rect2(bounds.position + Vector2(bevel.x,bevel.y),
		bounds.size - Vector2(bevel.x+bevel.z,bevel.y+bevel.w))
	var bevel_depth := (bevel.x+bevel.y+bevel.z+bevel.w)*0.25
	var rings: Array = [_ring(inner,front,width,height),_ring(bounds,front-bevel_depth,width,height),
		_ring(bounds,-thickness+bevel_depth,width,height),_ring(inner,-thickness,width,height)]
	var uvs: Array = []
	for ring: Array[Vector3] in rings:
		uvs.append(_plain_face_uv(ring,center,width,height,phase,true) if plain_clay else _uv_ring(ring,center,width,height))
	_quad(surface,rings[0],uvs[0],Vector3.BACK,color)
	_quad(surface,rings[3],uvs[3],Vector3.FORWARD,color)
	var outward := [Vector3.DOWN,Vector3.RIGHT,Vector3.UP,Vector3.LEFT]
	for i: int in 4:
		var j := (i+1)%4
		for k: int in 3:
			var a: Array[Vector3] = rings[k]
			var b: Array[Vector3] = rings[k+1]
			var au: Array[Vector2] = uvs[k]
			var bu: Array[Vector2] = uvs[k+1]
			var q: Array[Vector3] = [a[i],a[j],b[j],b[i]]
			var uv: Array[Vector2] = [au[i],au[j],bu[j],bu[i]]
			if plain_clay:
				uv = _plain_face_uv(q,center,width,height,phase,false)
			elif k == 1:
				# Returns use the same clay cell: map depth across the safe inset
				# in the axis perpendicular to the edge, never into another joint.
				if i%2 == 0:
					uv[2].y = center.y + (SAFE_HALF_V if i==2 else -SAFE_HALF_V)
					uv[3].y = uv[2].y
				else:
					uv[2].x = center.x + (SAFE_HALF_U if i==3 else -SAFE_HALF_U)
					uv[3].x = uv[2].x
			var direction: Vector3 = outward[i]
			if k == 0:
				direction += Vector3.BACK
			elif k == 2:
				direction += Vector3.FORWARD
			_quad(surface,q,uv,direction,color)

static func _quad(surface: SurfaceTool, q: Array[Vector3], uv: Array[Vector2],
		outward: Vector3, color: Color) -> void:
	var cross := (q[1]-q[0]).cross(q[2]-q[0])
	var flip := cross.dot(outward) > 0.0
	var normal := cross.normalized() * (-1.0 if flip else 1.0) * -1.0
	var order := [0,2,1,0,3,2] if flip else [0,1,2,0,2,3]
	for i: int in order:
		surface.set_normal(normal)
		surface.set_uv(uv[i])
		surface.set_color(color)
		surface.add_vertex(q[i])

## Cut the same corners of nested convex rings. All cuts remove material
## within existing bounds; corresponding edges remain parallel.
static func _clipped_ring(bounds: Rect2,z: float,width: float,height: float,cuts: Vector4) -> Array[Vector3]:
	var corners := _ring(bounds,z,width,height)
	var result: Array[Vector3] = []
	for i: int in 4:
		var p := corners[i]
		if cuts[i] > 0.0:
			result.append(p+(corners[(i+3)%4]-p).normalized()*cuts[i])
			result.append(p+(corners[(i+1)%4]-p).normalized()*cuts[i])
		else:
			result.append(p)
	return result

static func _cap(surface: SurfaceTool,points: Array[Vector3],uv: Array[Vector2],
		front: bool,color: Color) -> void:
	# Convex polygon, clockwise Godot front faces, no degenerate fan edges.
	for i: int in range(1,points.size()-1):
		var order := [0,i+1,i] if front else [0,i,i+1]
		for j: int in order:
			surface.set_normal(Vector3.BACK if front else Vector3.FORWARD)
			surface.set_uv(uv[j])
			surface.set_color(color)
			surface.add_vertex(points[j])

static func _aged_brick(surface: SurfaceTool,bounds: Rect2,center: Vector2,
		width: float,height: float,thickness: float,front: float,bevel: Vector4,
		color: Color,cuts: Vector4,plain_clay: bool,phase: Vector2) -> int:
	var inner := Rect2(bounds.position+Vector2(bevel.x,bevel.y),
		bounds.size-Vector2(bevel.x+bevel.z,bevel.y+bevel.w))
	var depth := (bevel.x+bevel.y+bevel.z+bevel.w)*0.25
	var rings: Array = [_clipped_ring(inner,front,width,height,cuts),
		_clipped_ring(bounds,front-depth,width,height,cuts),
		_clipped_ring(bounds,-thickness+depth,width,height,cuts),
		_clipped_ring(inner,-thickness,width,height,cuts)]
	var uvs: Array = []
	for ring: Array[Vector3] in rings:
		uvs.append(_plain_face_uv(ring,center,width,height,phase,true) if plain_clay else _uv_ring(ring,center,width,height))
	_cap(surface,rings[0],uvs[0],true,color)
	_cap(surface,rings[3],uvs[3],false,color)
	var n: int = rings[0].size()
	var uv_center := Vector2.ZERO
	for p: Vector2 in uvs[1]:
		uv_center += p/float(n)
	for i: int in n:
		var j := (i+1)%n
		var edge: Vector3 = rings[1][j]-rings[1][i]
		var outward := Vector3(edge.y,-edge.x,0).normalized()
		for k: int in 3:
			var a: Array[Vector3] = rings[k]
			var b: Array[Vector3] = rings[k+1]
			var au: Array[Vector2] = uvs[k]
			var bu: Array[Vector2] = uvs[k+1]
			var q: Array[Vector3] = [a[i],a[j],b[j],b[i]]
			var tex: Array[Vector2] = [au[i],au[j],bu[j],bu[i]]
			if plain_clay:
				tex = _plain_face_uv(q,center,width,height,phase,false)
			elif k == 1:
				# Interior clay crop for side faces, including diagonal
				# chips. Moving towards polygon interior avoids zero UV area.
				tex[2] = bu[j].lerp(uv_center,0.75)
				tex[3] = bu[i].lerp(uv_center,0.75)
			var direction := outward
			if k == 0:
				direction += Vector3.BACK
			elif k == 2:
				direction += Vector3.FORWARD
			_quad(surface,q,tex,direction,color)
	return 8*n-4

static func _backing(surface: SurfaceTool, bounds: Rect2, width: float, height: float,
		thickness: float) -> void:
	var a := _ring(bounds,-MORTAR_RECESS,width,height)
	var b := _ring(bounds,-thickness+MORTAR_RECESS,width,height)
	var au: Array[Vector2] = []
	for p: Vector3 in a:
		au.append(Vector2(p.x+width*0.5,height-p.y))
	_quad(surface,a,au,Vector3.BACK,Color.WHITE)
	_quad(surface,b,au,Vector3.FORWARD,Color.WHITE)
	var outward := [Vector3.DOWN,Vector3.RIGHT,Vector3.UP,Vector3.LEFT]
	for i: int in 4:
		var j := (i+1)%4
		var q: Array[Vector3] = [a[i],a[j],b[j],b[i]]
		var length := a[i].distance_to(a[j])
		var depth := thickness-2*MORTAR_RECESS
		var uv: Array[Vector2] = [Vector2.ZERO,Vector2(length,0),Vector2(length,depth),Vector2(0,depth)]
		_quad(surface,q,uv,outward[i],Color.WHITE)
