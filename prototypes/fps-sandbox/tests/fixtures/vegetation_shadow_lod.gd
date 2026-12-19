extends RefCounted
## Experimental independent grass casters. No production activation.
## The proxy duplicates instance data; allocated_bytes tracks the raw buffer payload.
## This fixture assumes the landscape instance transforms and colors are immutable.
const ENTER:=18.0
const EXIT:=26.0
const INTERVAL:=0.2
const BUDGET:=16
const Lod=preload("res://systems/lighting/cinematic_vegetation_lod.gd")
var entries:Array[Dictionary]=[]
var cache:Dictionary={}
var elapsed:=0.0
var enabled:=false
var allocated_bytes:=0

## The generator's ribbon topology is explicit. Preserve the actual root,
## outer middle row and tip of every blade; keep seed heads verbatim.
static func simplify(mesh:ArrayMesh,species:int,fine:bool)->ArrayMesh:
	if mesh==null or species<0 or species>2 or mesh.get_surface_count()!=1: return null
	var arrays:=mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var count:int=[10,8,11][species] if fine else [6,5,7][species]
	var stride:=36 if fine else 12
	if vertices.size()!=count*stride+(30 if fine and species==1 else 0): return null
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cursor:=0
	for blade in count:
		var left:=vertices[cursor]
		var right:=vertices[cursor+(8 if fine else 2)]
		var mid_left:=vertices[cursor+1]
		var mid_right:=vertices[cursor+(11 if fine else 5)]
		var tip_left:=vertices[cursor+stride-(11 if fine else 5)]
		var tip_right:=vertices[cursor+stride-1]
		# Retain the same clockwise orientation as the original outer ribbon.
		for v in [left,mid_left,right,right,mid_left,mid_right,mid_left,(tip_left+tip_right)*0.5,mid_right]:
			st.add_vertex(v)
		cursor+=stride
		if fine and species==1 and blade<2:
			for j in 15: st.add_vertex(vertices[cursor+j])
			cursor+=15
	st.generate_normals()
	return st.commit()

func attach(details:Node3D)->bool:
	if not entries.is_empty() or not is_instance_valid(details): return false
	for node in details.get_children():
		if not node is MultiMeshInstance3D or not node.has_meta("grass_shadow_bounds") or node.multimesh==null: continue
		var parts:=String(node.name).split("_")
		if parts.size()!=4 or not parts[3].is_valid_int(): continue
		var species:=int(parts[3])
		if species<0 or species>2 or node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON: continue
		var mm:MultiMesh=node.multimesh
		var fine:bool=node.has_meta("lod_reduced") and mm.mesh!=node.get_meta("lod_reduced")
		var source_mesh:=mm.mesh as ArrayMesh
		if source_mesh==null: continue
		# All geometry variants use the exact same instance transform buffer.
		if not cache.has(source_mesh): cache[source_mesh]=simplify(source_mesh,species,fine)
		if cache[source_mesh]==null: continue
		var buffer:=mm.buffer
		if buffer.is_empty(): continue
		var copy:=MultiMesh.new()
		copy.transform_format=mm.transform_format
		copy.use_colors=mm.use_colors
		copy.use_custom_data=mm.use_custom_data
		copy.mesh=cache[source_mesh]
		copy.instance_count=mm.instance_count
		copy.buffer=buffer
		copy.visible_instance_count=mm.visible_instance_count
		var bounds:AABB=node.get_meta("grass_shadow_bounds")
		copy.custom_aabb=bounds
		var proxy:=MultiMeshInstance3D.new()
		proxy.name="ShadowLOD_"+String(node.name)
		proxy.multimesh=copy
		proxy.material_override=node.material_override
		proxy.layers=node.layers
		proxy.extra_cull_margin=node.extra_cull_margin
		proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		proxy.visible=false
		# Child transform identity: follows source visibility and transform.
		node.add_child(proxy)
		entries.append({"node":node,"proxy":proxy,"bounds":bounds,"low":false,"original":node.cast_shadow,"species":species,"mesh":source_mesh})
		allocated_bytes+=buffer.size()*4
	return not entries.is_empty()

func _switch(entry:Dictionary,low:bool)->void:
	var node:MultiMeshInstance3D=entry.node
	var proxy:MultiMeshInstance3D=entry.proxy
	if not is_instance_valid(node) or not is_instance_valid(proxy) or entry.low==low: return
	if low:
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		proxy.visible=true
	else:
		proxy.visible=false
		node.cast_shadow=entry.original
	entry.low=low

func update(camera:Vector3,limit:int=BUDGET)->int:
	if not enabled or not camera.is_finite() or limit<=0: return 0
	var promotions:Array[Dictionary]=[]
	var reductions:Array[Dictionary]=[]
	for e in entries:
		var n:MultiMeshInstance3D=e.node
		if not is_instance_valid(n) or not is_instance_valid(e.proxy): continue
		var mm:MultiMesh=n.multimesh
		# Visible LOD may change; select corresponding silhouette without
		# replacing instance data. Never retain a proxy for the wrong tier.
		if mm.mesh!=e.mesh:
			var fine:bool=n.has_meta("lod_reduced") and mm.mesh!=n.get_meta("lod_reduced")
			if not cache.has(mm.mesh): cache[mm.mesh]=simplify(mm.mesh,e.species,fine)
			if cache[mm.mesh]==null:
				_switch(e,false)
				continue
			e.proxy.multimesh.mesh=cache[mm.mesh]
			e.mesh=mm.mesh
		if e.proxy.material_override!=n.material_override: e.proxy.material_override=n.material_override
		if e.proxy.multimesh.visible_instance_count!=mm.visible_instance_count: e.proxy.multimesh.visible_instance_count=mm.visible_instance_count
		var distance:=Lod.distance_squared(n.global_transform*e.bounds,camera)
		var wanted:=distance>(ENTER*ENTER if e.low else EXIT*EXIT)
		if wanted==e.low: continue
		var candidate:Dictionary={"entry":e,"distance":distance}
		if wanted: reductions.append(candidate)
		else: promotions.append(candidate)
	promotions.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.distance<b.distance)
	reductions.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.distance>b.distance)
	var changed:=0
	for candidate in promotions+reductions:
		if changed>=limit: break
		var e:Dictionary=candidate.entry
		_switch(e,not e.low)
		changed+=1
	return changed

func tick(delta:float,camera:Vector3)->int:
	if not enabled or not is_finite(delta) or delta<=0.0: return 0
	elapsed+=delta
	if elapsed<INTERVAL: return 0
	elapsed=fposmod(elapsed,INTERVAL)
	return update(camera)

func set_enabled(value:bool)->void:
	enabled=value
	elapsed=0.0
	if not value:
		for e in entries: _switch(e,false)

func state()->Dictionary:
	var low:=0
	var reference:=0
	var active:=0
	for e in entries:
		if not is_instance_valid(e.node) or not is_instance_valid(e.proxy): continue
		var mm:MultiMesh=e.node.multimesh
		var triangles:=Lod.triangles(mm.mesh)*mm.instance_count
		reference+=triangles
		active+=Lod.triangles(e.proxy.multimesh.mesh)*mm.instance_count if e.low else triangles
		low+=int(e.low)
	return {"eligible_batches":entries.size(),"reduced_batches":low,"reference_triangles":reference,"active_triangles":active,"instance_buffer_bytes":allocated_bytes,"mesh_variants":cache.size()}

func restore()->void:
	set_enabled(false)
	for e in entries:
		if is_instance_valid(e.proxy): e.proxy.free()
	entries.clear()
	cache.clear()
	allocated_bytes=0
