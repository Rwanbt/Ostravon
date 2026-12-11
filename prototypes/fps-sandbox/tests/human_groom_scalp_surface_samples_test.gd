extends SceneTree

const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Mask = preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok


func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply(dna),"Anatomical model"):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots"):
		quit(1)
		return
	var neutral: PackedVector3Array = canonical.evaluate(body).positions
	var small := Samples.new()
	var start: int = Time.get_ticks_usec()
	if not expect(small.configure(body.mesh,neutral,768),"Small density"):
		quit(1)
		return
	print("Surface sample configure 768 ms=",float(Time.get_ticks_usec()-start)/1000.0)
	var dense := Samples.new()
	start = Time.get_ticks_usec()
	if not expect(dense.configure(body.mesh,neutral,24576),"Maximum density actual anatomical mesh"):
		quit(1)
		return
	print("Surface sample configure 24576 ms=",float(Time.get_ticks_usec()-start)/1000.0)
	expect(dense.triangles.slice(0,768*3)==small.triangles and dense.weights.slice(0,768)==small.weights and dense.parents.slice(0,768)==small.parents and dense.margins.slice(0,768)==small.margins,"Stable deterministic prefix")
	start = Time.get_ticks_usec()
	var result: Dictionary = dense.evaluate(body)
	print("Surface sample evaluate neutral ms=",float(Time.get_ticks_usec()-start)/1000.0)
	if expect(not result.is_empty(),"Dense evaluation"):
		_geometry(body.mesh,dense,result,neutral)
		_spacing(result.positions,result.min_spacing_m)
		_morph(appearance,body,dense,result)
	_reject(body.mesh,neutral,dense)
	model.queue_free()
	print("Human groom scalp surface samples: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _geometry(mesh: ArrayMesh, samples: Samples, result: Dictionary, canonical: PackedVector3Array) -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var vertex_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var faces: Dictionary = {}
	for i: int in range(0,indices.size(),3):
		faces[Vector3i(indices[i],indices[i+1],indices[i+2])] = true
	var positions: PackedVector3Array = result.positions
	var normals: PackedVector3Array = result.normals
	expect(result.referenced_vertices>0 and result.referenced_vertices<vertices.size() and result.referenced_triangles>0 and result.referenced_triangles<positions.size(),"Compact referenced topology")
	print("Surface referenced vertices=",result.referenced_vertices," triangles=",result.referenced_triangles)
	var parent_counts := PackedInt32Array()
	parent_counts.resize(768)
	var partial: int = 0
	var min_margin: float = INF
	var bins: Array[int] = [0,0,0]
	var occupied: Dictionary = {}
	for i: int in positions.size():
		var ids := Vector3i(samples.triangles[i*3],samples.triangles[i*3+1],samples.triangles[i*3+2])
		var w: Vector3 = samples.weights[i]
		var point: Vector3 = vertices[ids.x]*w.x+vertices[ids.y]*w.y+vertices[ids.z]*w.z
		expect(faces.has(ids) and w.is_finite() and minf(w.x,minf(w.y,w.z))>=0.0 and absf(w.x+w.y+w.z-1.0)<0.000001,"Actual triangle barycentric binding")
		expect(point.distance_to(positions[i])<0.000001,"Exact neutral position")
		var normal: Vector3 = (vertex_normals[ids.x]*w.x+vertex_normals[ids.y]*w.y+vertex_normals[ids.z]*w.z).normalized()
		expect(normals[i].is_finite() and absf(normals[i].length()-1.0)<0.00001 and normals[i].dot(normal)>0.0,"Outward unit surface normal")
		var margin: float = Mask.signed_margin(point)
		expect(margin>=0.0 and absf(margin-result.margins[i])<0.000001,"All samples inside neutral mask")
		min_margin = minf(min_margin,margin)
		if minf(Mask.signed_margin(vertices[ids.x]),minf(Mask.signed_margin(vertices[ids.y]),Mask.signed_margin(vertices[ids.z])))<0.0:
			partial += 1
		if margin<0.003:
			bins[0] += 1
		elif margin<0.006:
			bins[1] += 1
		elif margin<0.009:
			bins[2] += 1
		var parent: int = result.parents[i]
		expect(parent>=0 and parent<768,"Valid canonical parent")
		parent_counts[parent] += 1
		if i%47==0:
			var best: int = -1
			var distance: float = INF
			for id: int in canonical.size():
				var candidate: float = point.distance_squared_to(canonical[id])
				if candidate<distance:
					best = id
					distance = candidate
			expect(parent==best,"Nearest canonical parent independently verified")
		occupied[point]=true
	expect(positions.size()==24576 and occupied.size()==24576,"Unique positions at maximum count")
	expect(partial>0,"Allowed samples actually include partial triangles")
	var used: int = 0
	for count: int in parent_counts:
		used += int(count>0)
	expect(used>=750,"Distributed parent coverage")
	var reference: Array[float] = _boundary_areas(vertices,indices)
	var densities: Array[float] = []
	for i: int in 3:
		densities.append(bins[i]/maxf(reference[i],0.000000001))
	expect(densities[0]<densities[1] and densities[1]<densities[2],"Boundary density transitions inward (area normalized)")
	print("Surface distribution min margin mm=",min_margin*1000," partial=",partial," parents=",used," counts=",bins," area=",reference," density=",densities)


## Independent deterministic triangle quadrature estimates equal-width
## boundary-band surface areas; sampling count alone is not a density test.
func _boundary_areas(vertices: PackedVector3Array, indices: PackedInt32Array) -> Array[float]:
	var result: Array[float] = [0.0,0.0,0.0]
	for offset: int in range(0,indices.size(),3):
		var a: Vector3 = vertices[indices[offset]]
		var b: Vector3 = vertices[indices[offset+1]]
		var c: Vector3 = vertices[indices[offset+2]]
		if maxf(a.y,maxf(b.y,c.y))<1.510:
			continue
		var area: float = (b-a).cross(c-a).length()*0.5
		for i: int in 8:
			for j: int in 8:
				var u: float = (i+0.5)/8.0
				var v: float = (j+0.5)/8.0
				if u+v>1.0:
					u=1.0-u
					v=1.0-v
				var margin: float = Mask.signed_margin(a*(1-u-v)+b*u+c*v)
				if margin>=0.0 and margin<0.009:
					result[mini(2,floori(margin/0.003))] += area/64.0
	return result


func _spacing(points: PackedVector3Array, expected: float) -> void:
	# Independent 3-D grid, using twice the promised spacing per cell to
	# measure nearest neighbors and quantify the distribution without N².
	var grid: Dictionary = {}
	var cell_size: float = expected*2.0
	for i: int in points.size():
		var cell := Vector3i((points[i]/cell_size).floor())
		if not grid.has(cell):
			grid[cell]=[]
		grid[cell].append(i)
	var distances := PackedFloat32Array()
	for i: int in points.size():
		var point: Vector3 = points[i]
		var cell := Vector3i((point/cell_size).floor())
		var nearest: float = INF
		for x: int in range(-1,2):
			for y: int in range(-1,2):
				for z: int in range(-1,2):
					for j: int in grid.get(cell+Vector3i(x,y,z),[]):
						if j!=i:
							nearest=minf(nearest,point.distance_to(points[j]))
		expect(nearest>=expected-0.000001,"Minimum sample spacing")
		distances.append(nearest)
	distances.sort()
	var median: float = distances[distances.size()/2]
	var p95: float = distances[floori(distances.size()*0.95)]
	expect(is_finite(p95) and median<expected*2.0,"Dense spatial distribution")
	print("Surface nearest distance mm: floor=",expected*1000," min=",distances[0]*1000," p50=",median*1000," p95=",p95*1000)


func _morph(appearance: Appearance, body: MeshInstance3D, samples: Samples, neutral: Dictionary) -> void:
	var original_triangles: PackedInt32Array = samples.triangles.duplicate()
	var original_weights: PackedVector3Array = samples.weights.duplicate()
	for settings: Dictionary in [{"height":-0.8,"head_width":0.6},{"gender":-0.7,"head_height":-0.45,"head_width":-0.6}]:
		var dna := DNA.new()
		for key: String in settings:
			expect(dna.set_morph(key,settings[key]),"Valid anatomy morph")
		expect(appearance.apply_anatomy(dna),"Apply morphology")
		var start: int = Time.get_ticks_usec()
		var result: Dictionary = samples.evaluate(body)
		print("Surface sample evaluate morph ms=",float(Time.get_ticks_usec()-start)/1000.0)
		if not expect(not result.is_empty() and result.positions!=neutral.positions,"Dense samples follow actual morph"):
			continue
		expect(result.parents==neutral.parents and result.margins==neutral.margins and samples.triangles==original_triangles and samples.weights==original_weights,"Neutral identity and bindings unchanged")
		var vertices: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var shapes: Array = body.mesh.surface_get_blend_shape_arrays(0)
		var normalized: bool = body.mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_NORMALIZED
		for i: int in range(0,samples.weights.size(),61):
			var corners := PackedVector3Array()
			for k: int in 3:
				var index: int = samples.triangles[i*3+k]
				var point: Vector3 = vertices[index]
				for shape: int in shapes.size():
					var target: PackedVector3Array = shapes[shape][Mesh.ARRAY_VERTEX]
					var value: float = body.get_blend_shape_value(shape)
					point += (target[index]-vertices[index] if normalized else target[index])*value
				corners.append(point)
			var w: Vector3 = samples.weights[i]
			var expected: Vector3 = corners[0]*w.x+corners[1]*w.y+corners[2]*w.z
			var normal: Vector3 = (corners[2]-corners[0]).cross(corners[1]-corners[0]).normalized()
			expect(expected.distance_to(result.positions[i])<0.000001 and normal.dot(result.normals[i])>0.99999,"Independent actual morph triangle interpolation")
		expect(samples.evaluate(body).positions==result.positions,"Repeat cached evaluation is deterministic")
	expect(appearance.apply_anatomy(DNA.new()),"Restore neutral anatomy")
	var restored: Dictionary = samples.evaluate(body)
	expect(not restored.is_empty() and restored.positions==neutral.positions and restored.normals==neutral.normals,"No morph accumulation on neutral restore")


func _reject(mesh: ArrayMesh, canonical: PackedVector3Array, samples: Samples) -> void:
	var saved: PackedVector3Array = samples.weights.duplicate()
	expect(not samples.configure(mesh,canonical,0) and not samples.configure(mesh,canonical,Samples.MAX_SAMPLES+1),"Reject invalid count")
	expect(not samples.configure(mesh,canonical.slice(0,767),768),"Reject wrong parent count")
	var bad: PackedVector3Array = canonical.duplicate()
	bad[0]=Vector3.INF
	expect(not samples.configure(mesh,bad,768),"Reject malformed parent")
	expect(not samples.configure(ArrayMesh.new(),canonical,768),"Reject unrelated mesh")
	expect(samples.weights==saved and samples.parents.size()==24576,"Failed configure preserves previous binding")
