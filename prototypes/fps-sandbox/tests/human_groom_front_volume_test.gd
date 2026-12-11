extends SceneTree

const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Mask = preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const Region = preload("res://systems/character/groom/anatomy/scalp_hairline_region.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const COUNT: int = 24576
const PREFIX: int = 3072
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _stats(data: Dictionary, sampler: Samples, mesh: ArrayMesh) -> Dictionary:
	var stats: Dictionary = {"front":0,"deep_front":0,"back":0,"top":0,"edge":0,"min_margin_mm":INF,"max_y":-INF}
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var occupied: Dictionary = {}
	var valid: bool = true
	for i: int in data.positions.size():
		var point: Vector3 = data.positions[i]
		var margin: float = data.margins[i]
		var bary: Vector3 = sampler.weights[i]
		var reconstructed: Vector3 = vertices[sampler.triangles[3*i]]*bary.x+vertices[sampler.triangles[3*i+1]]*bary.y+vertices[sampler.triangles[3*i+2]]*bary.z
		valid = valid and point.is_finite() and margin>0.0 and absf(Mask.signed_margin(point)-margin)<0.000001 and reconstructed.distance_to(point)<0.000001
		occupied[point] = true
		var azimuth: float = rad_to_deg(atan2(absf(point.x),point.z-Mask.CENTER_Z))
		if Region.front_weight(point,margin)>=0.5:
			stats.front += 1
		if azimuth<65.0 and margin>=0.025:
			stats.deep_front += 1
		if azimuth>=115.0:
			stats.back += 1
		if point.y>=1.650:
			stats.top += 1
		if margin<0.006:
			stats.edge += 1
		stats.min_margin_mm = minf(stats.min_margin_mm,margin*1000.0)
		stats.max_y = maxf(stats.max_y,point.y)
	expect(valid and occupied.size()==COUNT and data.positions.size()==COUNT,"True distinct surface roots within the mask")
	expect(stats.front==data.front_dense_count,"Neutral front count matches geometric weight")
	return stats

func _same_prefix(large: Samples, small: Samples) -> bool:
	return large.triangles.slice(0,PREFIX*3)==small.triangles and large.weights.slice(0,PREFIX)==small.weights and large.parents.slice(0,PREFIX)==small.parents and large.margins.slice(0,PREFIX)==small.margins

func _spacing(points: PackedVector3Array, minimum: float) -> void:
	var grid: Dictionary = {}
	var valid: bool = minimum>0.0
	for point: Vector3 in points:
		var cell := Vector3i((point/minimum).floor())
		for x: int in range(-1,2):
			for y: int in range(-1,2):
				for z: int in range(-1,2):
					for neighbor: Vector3 in grid.get(cell+Vector3i(x,y,z),[]):
						valid = valid and point.distance_to(neighbor)>=minimum-0.000001
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(point)
	expect(valid,"Actual roots retain their minimum spacing floor")

func _density_contract() -> void:
	var point := Vector3(0.0,1.650,0.12)
	var back := Vector3(0.0,1.650,-0.05)
	for bias: float in [0.0,0.5,1.0]:
		for volume: float in [0.0,0.5,1.0]:
			for margin: float in [-0.001,0.0,0.001,0.003,0.006,0.030]:
				for sample: Vector3 in [point,back]:
					var value: float = Region.density(sample,margin,bias,Samples.TRANSITION_M,volume)
					var edge: float = smoothstep(0.0,Samples.TRANSITION_M,margin)
					expect(value>=edge*0.32-0.000001 and value<=edge+0.000001,"Density respects posterior floor and mask edge envelope")
					if volume==0.0:
						expect(value==edge*lerpf(1.0-bias*0.68,1.0,Region.weight(sample,margin)),"Legacy formula exact")

func _run() -> void:
	_density_contract()
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var canonical := Roots.new()
	if not appearance.bind_model(model) or not appearance.apply(DNA.new()) or not canonical.load_canonical(appearance.body_mesh().mesh):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var neutral: PackedVector3Array = canonical.evaluate(body).positions
	for bias: float in [0.0,1.0]:
		var legacy := Samples.new()
		var explicit_zero := Samples.new()
		var broad := Samples.new()
		var small := Samples.new()
		if not expect(legacy.configure(body.mesh,neutral,COUNT,bias) and explicit_zero.configure(body.mesh,neutral,PREFIX,bias,0.0) and broad.configure(body.mesh,neutral,COUNT,bias,1.0) and small.configure(body.mesh,neutral,PREFIX,bias,1.0),"Full and prefix budgets configure"):
			quit(1)
			return
		expect(_same_prefix(legacy,explicit_zero),"Omitted and explicit zero have exact prefixes")
		expect(_same_prefix(broad,small),"Broad front mode retains deterministic prefixes")
		var a: Dictionary = legacy.evaluate(body)
		var b: Dictionary = broad.evaluate(body)
		var sa: Dictionary = _stats(a,legacy,body.mesh)
		var sb: Dictionary = _stats(b,broad,body.mesh)
		print("FRONT VOLUME bias=",bias," baseline=",sa," broad=",sb," spacing mm=",b.min_spacing_m*1000.0)
		expect(b.front_volume==1.0 and a.front_volume==0.0,"Volume metadata")
		expect(sb.front>sa.front*1.15 and sb.deep_front>sa.deep_front*1.10,"Front and deeper frontal interior gain")
		expect(sa.top>0 and sb.back>=sa.back*0.70 and sb.top>=sa.top*0.75,"Keep posterior and top populations")
		expect(sb.edge<=sa.edge*1.10,"No edge population overfill")
		_spacing(b.positions,b.min_spacing_m)
		for invalid: float in [-0.01,1.01,NAN,INF]:
			expect(not broad.configure(body.mesh,neutral,PREFIX,bias,invalid) and broad._front_volume==1.0 and broad.triangles.size()==COUNT*3 and _same_prefix(broad,small),"Invalid volume atomic refusal")
	model.free()
	print("Human groom front volume: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
