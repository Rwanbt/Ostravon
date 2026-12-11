extends SceneTree

const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const Old = preload("res://systems/character/groom/rendering/fiber_preview_mesh.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const RADIUS: float = 0.00004
const SPREAD: float = 0.0025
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

func _curve(count: int = 16) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i: int in count:
		var t: float = float(i)/(count-1)
		result.append(Vector3(0,0.12*t,0.025*t*t))
	return result

func _run() -> void:
	_small()
	_upper()
	_upper_batches()
	_rejections()
	_scalp()
	print("Human groom volumetric mesh: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _small() -> void:
	var points: PackedVector3Array = _curve()
	var curves: Dictionary[int,PackedVector3Array] = {7:points}
	var options: Dictionary = {"spread_m":SPREAD,"variation":0.0,"clump":0.0,"pin_fractions":{7:[0.37,0.8]}}
	var built: Dictionary = Volume.build(curves,16,RADIUS,1.0,options)
	if not expect(not built.is_empty() and built.get("fibers",0)==16,"16-fiber bundle"):
		return
	var arrays: Array = built.mesh.surface_get_arrays(0)
	var count: int = built.effective_samples_max
	expect(count==18 and built.vertices==16*count*3 and built.triangles==16*(count-1)*6,"Expected indexed tube topology including inserted pins")
	expect(built.pin_samples==2 and built.max_pin_offset_m<=0.000001,"Pinned sample diagnostics")
	expect(built.max_pin_radius_m>0.0 and built.max_pin_radius_m<=RADIUS+0.0000001,"Pinned tube radius separately bounded")
	expect(built.max_offset_m<=SPREAD,"Bounded lateral spread")
	_verify_arrays(arrays)
	_verify_centers(points,arrays,16,count,[0.37,0.8])
	var again: Dictionary = Volume.build(curves,16,RADIUS,1.0,options)
	expect(again.mesh.surface_get_arrays(0)==arrays,"Deterministic complete arrays")
	expect(curves[7]==points,"Source curves unchanged")
	var varied: Dictionary = Volume.build(curves,16,RADIUS,1.0,{"variation":1.0})
	if expect(not varied.is_empty(),"Natural variance enabled"):
		expect(varied.max_offset_m<=SPREAD+0.000001,"Flyaway stays within declared spread")
		var va: Array = varied.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = va[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = va[Mesh.ARRAY_COLOR]
		var first: int = varied.effective_samples_max*3
		expect(colors[0]!=colors[first],"Per-fiber tone variance")
		var tip_a: Vector3 = _center(vertices,first-3)
		var tip_b: Vector3 = _center(vertices,first*2-3)
		expect(absf(tip_a.y-tip_b.y)>0.000001,"Terminal length variance")
		expect(absf(vertices[0].distance_to(vertices[1])-vertices[first].distance_to(vertices[first+1]))>0.0000001,"Width variance")

func _upper() -> void:
	var points: PackedVector3Array = _curve()
	var curves: Dictionary[int,PackedVector3Array] = {0:points,1:points}
	var options: Dictionary = {"independent_roots":true,"spread_m":0.0,"variation":0.0,"pin_fractions":{1:[0.5]}}
	var base: Dictionary = Volume.build(curves,1,RADIUS,1.0,options)
	var mixed: Dictionary = Volume.build(curves,1,RADIUS,1.0,options.merged({"upper_ids":{0:true}}))
	if not expect(not base.is_empty() and not mixed.is_empty(),"Mixed upper and finishing mesh"):
		return
	expect(mixed.vertices-base.vertices==points.size()*3 and mixed.triangles-base.triangles==(points.size()-1)*6,"Exact additional radial topology")
	expect(mixed.fibers==base.fibers and mixed.pin_samples==base.pin_samples and mixed.max_pin_offset_m==0.0,"No duplicated roots or lost pins")
	var a: Array = base.mesh.surface_get_arrays(0)
	var b: Array = mixed.mesh.surface_get_arrays(0)
	var va: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var vb: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
	var worst_center: float = 0.0
	var worst_radius: float = 0.0
	for i: int in points.size():
		var center: Vector3 = _center(va,i*3)
		var upper_center := Vector3.ZERO
		for j: int in 6:
			upper_center += vb[i*6+j]/6.0
		worst_center = maxf(worst_center,center.distance_to(upper_center))
		for j: int in 6:
			worst_radius = maxf(worst_radius,absf(vb[i*6+j].distance_to(upper_center)-va[i*3].distance_to(center)))
	expect(worst_center<0.000001 and worst_radius<0.000001,"Same centers and physical radius")
	for attribute: int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_COLOR]:
		expect(a[attribute].slice(points.size()*3)==b[attribute].slice(points.size()*6),"Finishing attribute unchanged")
	_verify_arrays(b)
	expect(Volume.build(curves,1,RADIUS,1.0,options.merged({"upper_ids":{1:true}})).is_empty(),"Reject upper conversion of pinned root")
	expect(Volume.build(curves,1,RADIUS,1.0,options.merged({"upper_ids":{99:true}})).is_empty(),"Reject unknown upper ID")
	expect(Volume.build(curves,1,RADIUS,1.0,options.merged({"upper_ids":{0:1}})).is_empty(),"Reject non-boolean upper ID flag")
	var repeated: Dictionary = Volume.build(curves,1,RADIUS,1.0,options.merged({"upper_ids":{0:true}}))
	expect(repeated.mesh.surface_get_arrays(0)==b,"Deterministic mixed mesh")
	print("Upper tube center error m=",worst_center," radius error m=",worst_radius)

func _upper_batches() -> void:
	var count: int = Volume.Limits.HIGH_DENSITY_ROOTS+1
	var curves: Dictionary[int,PackedVector3Array] = {}
	var points: PackedVector3Array = _curve(4)
	for id: int in count:
		curves[id] = points
	var upper: Dictionary = {0:true,Volume.Limits.MASTER_BATCH_ROOTS:true,count-1:true}
	var budget: int = (count+upper.size())*4*3
	var built: Dictionary = Volume.build(curves,1,RADIUS,1.0,{"independent_roots":true,"spread_m":0.0,"variation":0.0,"max_samples":4,"max_vertices":budget,"upper_ids":upper})
	if not expect(not built.is_empty(),"Master mixed batch geometry"):
		return
	expect(built.fibers==count and built.skipped_roots==0,"Master mixed source accounting")
	expect(built.vertices==budget and built.triangles==(count+upper.size())*3*6,"Master weighted budget and topology")
	expect(built.master_batches==3 and built.mesh.get_surface_count()==3 and built.sample_cap==4,"Master mixed batch partition")
	expect(built.mesh.surface_get_array_len(0)==(Volume.Limits.MASTER_BATCH_ROOTS+1)*12 and built.mesh.surface_get_array_len(2)==24,"Upper IDs preserved across batch boundaries")
	expect(Volume.build(curves,1,RADIUS,1.0,{"independent_roots":true,"spread_m":0.0,"max_samples":4,"max_vertices":budget-1,"upper_ids":upper}).is_empty(),"Reject insufficient master mixed budget")

func _verify_arrays(arrays: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	expect(vertices.size()==normals.size() and tangents.size()==vertices.size()*4,"Vertex attributes")
	for i: int in vertices.size():
		var normal: Vector3 = normals[i]
		var tangent := Vector3(tangents[4*i],tangents[4*i+1],tangents[4*i+2])
		expect(vertices[i].is_finite() and absf(normal.length()-1.0)<0.001 and absf(tangent.length()-1.0)<0.001 and absf(normal.dot(tangent))<0.001,"Finite orthonormal transported frame")
	for i: int in range(0,indices.size(),3):
		var a: int = indices[i]
		var b: int = indices[i+1]
		var c: int = indices[i+2]
		if not expect(a>=0 and a<vertices.size() and b>=0 and b<vertices.size() and c>=0 and c<vertices.size(),"Index range"):
			return
		var face: Vector3 = (vertices[c]-vertices[a]).cross(vertices[b]-vertices[a]).normalized()
		expect(face.dot(normals[a]+normals[b]+normals[c])>0.0,"Outward clockwise faces")

func _center(vertices: PackedVector3Array, start: int) -> Vector3:
	return (vertices[start]+vertices[start+1]+vertices[start+2])/3.0

func _at_arc(points: PackedVector3Array, fraction: float) -> Vector3:
	var total: float = 0.0
	for i: int in range(1,points.size()):
		total += points[i].distance_to(points[i-1])
	var remaining: float = total*fraction
	for i: int in range(1,points.size()):
		var length: float = points[i].distance_to(points[i-1])
		if remaining<=length:
			return points[i-1].lerp(points[i],remaining/length)
		remaining -= length
	return points[-1]

func _verify_centers(points: PackedVector3Array, arrays: Array, fibers: int, count: int, pins: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var centers := PackedVector3Array()
	var max_offset: float = 0.0
	for fiber: int in fibers:
		var seen: int = 0
		for i: int in count:
			var start: int = (fiber*count+i)*3
			var fraction: float = uv[start].x
			var center: Vector3 = _center(vertices,start)
			var offset: float = center.distance_to(_at_arc(points,fraction))
			max_offset = maxf(max_offset,offset)
			expect(offset<=SPREAD+0.000002,"Actual bounded offset")
			if i==0:
				expect(center.distance_to(points[0])<0.000001,"Exact shared root center")
			for pin: float in pins:
				if absf(fraction-pin)<0.000001:
					seen += 1
					expect(offset<0.000001,"Actual pin center coincides with original arc")
			if i==count/2:
				centers.append(center)
		expect(seen==pins.size(),"Every fiber contains every requested pin")
	for first: int in centers.size():
		for second: int in range(first+1,centers.size()):
			expect(centers[first].distance_to(centers[second])>0.000001,"Distinct stratified fiber centers")
	print("Volumetric actual max lateral offset mm=",max_offset*1000)

func _rejections() -> void:
	var curves: Dictionary[int,PackedVector3Array] = {0:_curve(64)}
	expect(Volume.build(curves,0,RADIUS).is_empty() and Volume.build(curves,33,RADIUS).is_empty(),"Reject invalid fiber count")
	expect(Volume.build(curves,16,NAN).is_empty() and Volume.build(curves,16,RADIUS,5.0).is_empty(),"Reject invalid radius and scale")
	for options: Dictionary in [{"spread_m":NAN},{"clump":1.1},{"variation":-1},{"max_vertices":1500001},{"max_vertices":12.5},{"max_samples":3},{"pin_fractions":{3:[0.4]}},{"pin_fractions":{0:[NAN]}},{"pin_fractions":{0:[true]}},{"unexpected":0}]:
		expect(Volume.build(curves,16,RADIUS,1.0,options).is_empty(),"Reject invalid options")
	expect(Volume.build(curves,16,RADIUS,1.0,{"max_vertices":100}).is_empty(),"Impossible budget rejects atomically")
	expect(Volume.build(curves,16,RADIUS,1.0,{"max_samples":4,"pin_fractions":{0:[0.2,0.4,0.6,0.8]}}).is_empty(),"Never discard required pins to satisfy budget")
	var limited: Dictionary = Volume.build(curves,16,RADIUS,1.0,{"max_vertices":480,"pin_fractions":{0:[0.4]}})
	expect(not limited.is_empty() and limited.vertices==480 and limited.effective_samples_max==10 and limited.resampled_roots==1,"Explicit effective sampling under budget")
	var invalid: Dictionary[int,PackedVector3Array] = {0:PackedVector3Array([Vector3.ZERO,Vector3.INF,Vector3.UP,Vector3.DOWN])}
	var skipped: Dictionary = Volume.build(invalid,16,RADIUS)
	expect(not skipped.is_empty() and skipped.skipped_roots==1 and skipped.fibers==0 and skipped.mesh.get_surface_count()==0,"Invalid unpinned roots counted, no geometry")
	expect(Volume.build(invalid,16,RADIUS,1.0,{"pin_fractions":{0:[0.5]}}).is_empty(),"Invalid pinned root cannot silently disappear")
	var endpoint_pins: Dictionary = Volume.build(curves,4,RADIUS,1.0,{"max_samples":64,"pin_fractions":{0:[0.0,1.0,1.0]}})
	expect(not endpoint_pins.is_empty() and endpoint_pins.pin_samples==2 and endpoint_pins.resampled_roots==0,"Deduplicate exact endpoint pins and retain all authored knots")
	_corner()

func _corner() -> void:
	var points := PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0,0.02,0),Vector3(0,0.03,0),
		Vector3(0.01,0.03,0),Vector3(0.02,0.03,0),Vector3(0.03,0.03,0),Vector3(0.04,0.03,0)])
	var curves: Dictionary[int,PackedVector3Array] = {0:points}
	var result: Dictionary = Volume.build(curves,4,RADIUS,1.0,{"spread_m":0.0,"variation":0.0,"max_samples":4})
	if expect(not result.is_empty() and result.effective_samples_max==4,"Budgeted corner fixture"):
		var vertices: PackedVector3Array = result.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var retained: bool = false
		for i: int in 4:
			retained = retained or _center(vertices,i*3).distance_to(points[3])<0.000001
		expect(retained,"Highest-deviation authored corner survives budget")

func _scalp() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance: RefCounted = Appearance.new()
	var dna: RefCounted = DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply(dna),"Anatomical model"):
		model.queue_free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var roots := Roots.new()
	if not expect(roots.load_canonical(body.mesh),"Canonical roots"):
		model.queue_free()
		return
	var fitted: Dictionary = roots.evaluate(body)
	var curves: Dictionary[int,PackedVector3Array] = {}
	var points: PackedVector3Array = _curve(16)
	for id: int in fitted.positions.size():
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		curves[id] = frame*points
	expect(curves.size()==768,"768 anatomical root positions and frames")
	_benchmark(curves)
	model.queue_free()

func _benchmark(curves: Dictionary[int,PackedVector3Array]) -> void:
	var start: int = Time.get_ticks_usec()
	var legacy: Dictionary = Old.build(curves,4,RADIUS)
	var legacy_ms: float = (Time.get_ticks_usec()-start)/1000.0
	start = Time.get_ticks_usec()
	var same: Dictionary = Volume.build(curves,4,RADIUS)
	var same_ms: float = (Time.get_ticks_usec()-start)/1000.0
	expect(not legacy.is_empty() and not same.is_empty() and same.vertices==legacy.vertices,"Matched 768-root comparator")
	print("Matched CPU build: old_ms=",legacy_ms," volume_ms=",same_ms," vertices=",same.get("vertices",0))
	legacy.clear()
	same.clear()
	for density: int in [16,32]:
		start = Time.get_ticks_usec()
		var built: Dictionary = Volume.build(curves,density,RADIUS)
		var elapsed_ms: float = (Time.get_ticks_usec()-start)/1000.0
		if expect(not built.is_empty(),"Full anatomical density %d"%density):
			expect(built.fibers==768*density and built.vertices==768*density*16*3 and built.vertices<=1200000,"Actual full-density count and budget")
			expect(built.skipped_roots==0 and built.mesh.get_surface_count()==1,"All anatomical roots rendered")
			print("Volumetric scalp CPU: fibers=",built.fibers," vertices=",built.vertices," triangles=",built.triangles," ms=",elapsed_ms)
