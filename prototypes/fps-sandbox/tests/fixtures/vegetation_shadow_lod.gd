extends RefCounted
## Experimental independent grass casters. No production activation.
## The proxy duplicates instance data; allocated_bytes tracks the raw buffer payload.
## This fixture assumes the landscape instance transforms and colors are immutable.
const ENTER:=18.0
const EXIT:=26.0
const INTERVAL:=0.2
const BUDGET:=16
const Lod=preload("res://systems/lighting/cinematic_vegetation_lod.gd")
## Typed entries: the 0.2 s scan touches every batch, and Dictionary lookups
## dominated its CPU cost (C8.8).
class Entry:
	var node:MultiMeshInstance3D
	var proxy:MultiMeshInstance3D
	var bounds:AABB
	## World-space bounds, cached: transforms are immutable in this fixture.
	var world_bounds:AABB
	var low:=false
	var original:GeometryInstance3D.ShadowCastingSetting
	var species:=0
	var mesh:Mesh
	var source:MultiMesh
	## Visible mesh -> shadow-only proxy built from it.
	var proxies:Dictionary
	var distance:=0.0
var entries:Array[Entry]=[]
var cache:Dictionary={}
var elapsed:=0.0
var enabled:=false
var allocated_bytes:=0
## Last update() split, microseconds: batch scan vs caster switches.
var last_scan_usec:=0
var last_switch_usec:=0
var last_retargets:=0
var last_retarget_usec:=0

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

func _make_proxy(node:MultiMeshInstance3D,mm:MultiMesh,buffer:PackedFloat32Array,mesh:Mesh,bounds:AABB,label:String)->MultiMeshInstance3D:
	var copy:=MultiMesh.new()
	copy.transform_format=mm.transform_format
	copy.use_colors=mm.use_colors
	copy.use_custom_data=mm.use_custom_data
	copy.mesh=mesh
	copy.instance_count=mm.instance_count
	copy.buffer=buffer
	copy.visible_instance_count=mm.visible_instance_count
	copy.custom_aabb=bounds
	var proxy:=MultiMeshInstance3D.new()
	proxy.name=label
	proxy.multimesh=copy
	proxy.material_override=node.material_override
	proxy.layers=node.layers
	proxy.extra_cull_margin=node.extra_cull_margin
	proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	proxy.visible=false
	# Child transform identity: follows source visibility and transform.
	node.add_child(proxy)
	return proxy

func _eligible(node:Node)->int:
	if not node is MultiMeshInstance3D or not node.has_meta("grass_shadow_bounds") or node.multimesh==null: return -1
	var parts:=String(node.name).split("_")
	if parts.size()!=4 or not parts[3].is_valid_int(): return -1
	var species:=int(parts[3])
	if species<0 or species>2 or node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON: return -1
	return species

## One prebuilt proxy per visible tier. Assigning MultiMesh.mesh while moving
## cost 1-5 ms per retarget on RTX3060/Linux (C8.8); visibility switches do not.
func attach(details:Node3D)->bool:
	if not entries.is_empty() or not is_instance_valid(details): return false
	# The fine tier of a batch already reduced by the visible LOD is shared
	# with fine batches of the same species.
	var fine_by_species:={}
	for node in details.get_children():
		var species:=_eligible(node)
		if species<0 or not node.has_meta("lod_reduced"): continue
		if node.multimesh.mesh!=node.get_meta("lod_reduced"): fine_by_species[species]=node.multimesh.mesh
	for node in details.get_children():
		var species:=_eligible(node)
		if species<0: continue
		var mm:MultiMesh=node.multimesh
		var source_mesh:=mm.mesh as ArrayMesh
		var buffer:=mm.buffer
		if source_mesh==null or buffer.is_empty(): continue
		var tiers:={}
		if node.has_meta("lod_reduced"):
			var reduced:=node.get_meta("lod_reduced") as ArrayMesh
			tiers[reduced]=false
			var fine_mesh:ArrayMesh=source_mesh if source_mesh!=reduced else fine_by_species.get(species)
			if fine_mesh!=null: tiers[fine_mesh]=true
		else:
			tiers[source_mesh]=false
		if not tiers.has(source_mesh): continue
		var proxies:={}
		for mesh in tiers:
			if not cache.has(mesh): cache[mesh]=simplify(mesh,species,tiers[mesh])
			if cache[mesh]!=null: proxies[mesh]=null
		if not proxies.has(source_mesh): continue
		var bounds:AABB=node.get_meta("grass_shadow_bounds")
		var index:=0
		for mesh in proxies:
			proxies[mesh]=_make_proxy(node,mm,buffer,cache[mesh],bounds,"ShadowLOD_%s_%d"%[node.name,index])
			index+=1
			allocated_bytes+=buffer.size()*4
		var entry:=Entry.new()
		entry.node=node
		entry.proxies=proxies
		entry.proxy=proxies[source_mesh]
		entry.bounds=bounds
		entry.world_bounds=node.global_transform*bounds
		entry.original=node.cast_shadow
		entry.species=species
		entry.mesh=source_mesh
		entry.source=mm
		entries.append(entry)
	return not entries.is_empty()

func _switch(entry:Entry,low:bool)->void:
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

# Bring an active (or activating) proxy in line with the visible batch: tier,
# material and visible count. Inactive proxies may be stale; they are synced
# here before they cast (C8.8 keeps the scan to distance tests otherwise).
func _sync(e:Entry)->bool:
	var mm:=e.source
	if mm.mesh!=e.mesh:
		var next:MultiMeshInstance3D=e.proxies.get(mm.mesh)
		if next==null or not is_instance_valid(next) or not is_instance_valid(e.node): return false
		var retarget:=Time.get_ticks_usec()
		if e.low:
			e.proxy.visible=false
			next.visible=true
		e.proxy=next
		e.mesh=mm.mesh
		last_retarget_usec+=Time.get_ticks_usec()-retarget
		last_retargets+=1
	var material:=e.node.material_override
	if material!=e.proxy.material_override: e.proxy.material_override=material
	var count:=mm.visible_instance_count
	if count!=e.proxy.multimesh.visible_instance_count: e.proxy.multimesh.visible_instance_count=count
	return true

## Material and visible-count changes are rare (receiver switch, lab apply):
## audit a quarter of the active proxies per update, so a change is caught
## within four updates (0.8 s) without reading every batch each time.
const AUDIT_SLICES:=4
var _audit_slice:=0
func _audit()->void:
	for i in range(_audit_slice,entries.size(),AUDIT_SLICES):
		var e:=entries[i]
		if e.low: _sync(e)
	_audit_slice=(_audit_slice+1)%AUDIT_SLICES

## Immediate resynchronization of every active proxy (e.g. after a receiver
## or profile change applied by the caller).
func resync()->void:
	for e in entries:
		if e.low: _sync(e)

func update(camera:Vector3,limit:int=BUDGET)->int:
	if not enabled or not camera.is_finite() or limit<=0: return 0
	var began:=Time.get_ticks_usec()
	var promotions:Array[Entry]=[]
	var reductions:Array[Entry]=[]
	last_retargets=0
	last_retarget_usec=0
	var enter:=ENTER*ENTER
	var exit:=EXIT*EXIT
	for e in entries:
		if e.low and e.source.mesh!=e.mesh and not _sync(e):
			_switch(e,false)
			continue
		var b:=e.world_bounds
		var distance:=camera.distance_squared_to(camera.clamp(b.position,b.end))
		var wanted:=distance>(enter if e.low else exit)
		if wanted==e.low: continue
		e.distance=distance
		if wanted: reductions.append(e)
		else: promotions.append(e)
	if promotions.size()>1: promotions.sort_custom(func(x:Entry,y:Entry)->bool: return x.distance<y.distance)
	if reductions.size()>1: reductions.sort_custom(func(x:Entry,y:Entry)->bool: return x.distance>y.distance)
	var switching:=Time.get_ticks_usec()
	var changed:=0
	for e in promotions+reductions:
		if changed>=limit: break
		if not e.low and not _sync(e): continue
		_switch(e,not e.low)
		changed+=1
	_audit()
	last_scan_usec=switching-began
	last_switch_usec=Time.get_ticks_usec()-switching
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
		for p in e.proxies.values():
			if is_instance_valid(p): p.free()
	entries.clear()
	cache.clear()
	allocated_bytes=0
