extends RefCounted
## Main-thread, live-only cache of immutable ribbon geometry. Never mutate a
## published MultiMesh, strip mesh or curve texture. Node-level visibility,
## transforms, custom bounds and ShaderMaterials are deliberately independent.
## The budget counts live raw texture/instance/strip payloads, not driver VRAM,
## material overhead, transient packing arrays or allocations outside this pool.
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const Appearance = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
const SHADER = preload("res://systems/character/groom/rendering/hair_gpu_ribbon.gdshader")
const MAX_RAW_BYTES: int = 32*1024*1024
const TEX_WIDTH: int = 2048
const MAX_POINTS: int = 64
const INSTANCE_FLOATS: int = 16
const MAX_ENTRIES: int = 256
const MATERIAL_EXTRAS: Array[String] = ["density_valid","density_volume","density_min","density_size","density_cell_m","density_decode","occlusion_strength"]
static var _entries: Dictionary = {}
static var _hits: int = 0
static var _misses: int = 0
static var _rejects: int = 0

## Trusted internal pack() output only, not a document decoder.
## Empty result means no publication; the caller may explicitly choose an
## unshared path. No geometry is silently evicted while still referenced.
static func build(packed: Dictionary, material: ShaderMaterial) -> Dictionary:
	if not Thread.is_main_thread():
		return {}
	var started: int = Time.get_ticks_usec()
	if not is_instance_valid(material):
		_rejects += 1
		return {}
	var plan: Dictionary = _plan(packed)
	if plan.is_empty():
		_rejects += 1
		return {}
	var live: int = _prune_and_count()
	var key: String = plan.key
	var hit: bool = _entries.has(key)
	var geometry: Dictionary
	if hit:
		geometry = _resolve(_entries[key])
		# A caller may retain only one resource after freeing its nodes.
		# Keep accounting for it; don't silently replace a partially live key.
		if geometry.is_empty():
			_rejects += 1
			return {}
		_hits += 1
	else:
		if live+int(plan.bytes)>MAX_RAW_BYTES or _entries.size()>=MAX_ENTRIES:
			_rejects += 1
			return {}
		geometry = _create_geometry(packed)
		if geometry.is_empty():
			_rejects += 1
			return {}
		_entries[key] = _weak_entry(geometry,packed)
		_misses += 1
		live += int(plan.bytes)
	var node := Node3D.new()
	node.name = "ExperimentalGpuRibbonGroom"
	var materials: Array[ShaderMaterial] = []
	for i: int in packed.groups.size():
		var m := ShaderMaterial.new()
		m.shader = SHADER
		for parameter: String in Appearance.DEFAULTS:
			m.set_shader_parameter(parameter,material.get_shader_parameter(parameter))
		for parameter: String in MATERIAL_EXTRAS:
			m.set_shader_parameter(parameter,material.get_shader_parameter(parameter))
		m.set_shader_parameter("curve_data",geometry.texture)
		m.set_shader_parameter("knot_count",packed.groups[i].points)
		var child := MultiMeshInstance3D.new()
		child.multimesh = geometry.multis[i]
		child.material_override = m
		child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		child.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		node.add_child(child)
		materials.append(m)
	var result: Dictionary = packed.duplicate()
	result.erase("data")
	result.erase("groups")
	result.node = node
	result.materials = materials
	result.group_count = packed.groups.size()
	result.build_ms = (Time.get_ticks_usec()-started)/1000.0
	result.pool_hit = hit
	result.pool_key = key
	result.pool_raw_bytes = live
	result.pool_shared = true
	return result

static func prune() -> void:
	if Thread.is_main_thread():
		_prune_and_count()

static func stats() -> Dictionary:
	if not Thread.is_main_thread():
		return {}
	var live: int = _prune_and_count()
	return {"raw_bytes":live,"max_raw_bytes":MAX_RAW_BYTES,"entries":_entries.size(),
		"max_entries":MAX_ENTRIES,"hits":_hits,"misses":_misses,"rejects":_rejects}

## Hash exact padded texture data and instance bytes, ordered group metadata
## (including source IDs), dimensions and AABB. No material or timing metadata.
static func _plan(packed: Dictionary) -> Dictionary:
	var size: Variant = packed.get("size")
	var data: Variant = packed.get("data")
	var groups: Variant = packed.get("groups")
	var bounds: Variant = packed.get("bounds")
	if not size is Vector2i or size.x!=TEX_WIDTH or size.y<1 or size.y>ceili(float(Limits.MAX_ROOTS*MAX_POINTS)/TEX_WIDTH):
		return {}
	if not data is PackedFloat32Array or data.size()!=size.x*size.y*4 or not groups is Array or groups.is_empty() or groups.size()>MAX_POINTS-1:
		return {}
	if not bounds is AABB or not bounds.position.is_finite() or not bounds.size.is_finite() or bounds.size.x<=0.0 or bounds.size.y<=0.0 or bounds.size.z<=0.0:
		return {}
	var texture_bytes: int = data.size()*4
	if texture_bytes>MAX_RAW_BYTES or packed.get("texture_bytes")!=texture_bytes:
		return {}
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256)!=OK:
		return {}
	context.update(var_to_bytes(["avatar-ribbon-v1",size,bounds,groups.size()]))
	context.update(data.to_byte_array())
	var total_instances: int = 0
	var total_points: int = 0
	var strip_bytes: int = 0
	var last_count: int = 1
	for group: Variant in groups:
		if not group is Dictionary or not group.get("points") is int or not group.get("instances") is int or not group.get("ids") is PackedInt32Array or not group.get("buffer") is PackedFloat32Array:
			return {}
		var count: int = group.points
		var instances: int = group.instances
		if count<=last_count or count>MAX_POINTS or instances<1 or instances>Limits.MAX_ROOTS or group.ids.size()!=instances or group.buffer.size()!=instances*INSTANCE_FLOATS:
			return {}
		total_instances += instances
		total_points += count*instances
		if total_instances>Limits.MAX_ROOTS or total_points>Limits.MAX_ROOTS*MAX_POINTS:
			return {}
		strip_bytes += _strip_bytes(count)
		last_count = count
		context.update(var_to_bytes([count,instances]))
		context.update(group.ids.to_byte_array())
		context.update(group.buffer.to_byte_array())
	var instance_bytes: int = total_instances*INSTANCE_FLOATS*4
	var raw: int = texture_bytes+instance_bytes+strip_bytes
	if raw>MAX_RAW_BYTES or packed.get("instance_bytes")!=instance_bytes or packed.get("source_count")!=total_instances or packed.get("source_points")!=total_points or size.y!=ceili(float(total_points)/TEX_WIDTH) or packed.get("triangles")!=2*(total_points-total_instances) or packed.get("vertices")!=2*total_points:
		return {}
	return {"key":context.finish().hex_encode(),"bytes":raw}

static func _create_geometry(packed: Dictionary) -> Dictionary:
	var size: Vector2i = packed.size
	var data: PackedFloat32Array = packed.data
	var image: Image = Image.create_from_data(size.x,size.y,false,Image.FORMAT_RGBAF,data.to_byte_array())
	if image==null or image.is_empty():
		return {}
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	if texture==null:
		return {}
	var multis: Array[MultiMesh] = []
	for group: Dictionary in packed.groups:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		multi.mesh = _strip(group.points)
		multi.instance_count = group.instances
		multi.buffer = group.buffer
		multi.custom_aabb = packed.bounds
		multis.append(multi)
	return {"texture":texture,"multis":multis}

static func _weak_entry(geometry: Dictionary,packed: Dictionary) -> Dictionary:
	var multi_refs: Array[WeakRef] = []
	var resources: Array[Dictionary] = [{"ref":weakref(geometry.texture),"bytes":packed.texture_bytes}]
	for i: int in geometry.multis.size():
		var multi: MultiMesh = geometry.multis[i]
		var ref: WeakRef = weakref(multi)
		multi_refs.append(ref)
		resources.append({"ref":ref,"bytes":packed.groups[i].instances*INSTANCE_FLOATS*4})
		resources.append({"ref":weakref(multi.mesh),"bytes":_strip_bytes(packed.groups[i].points)})
	return {"texture":resources[0].ref,"multis":multi_refs,"resources":resources}

static func _resolve(entry: Dictionary) -> Dictionary:
	var texture: ImageTexture = entry.texture.get_ref()
	if texture==null:
		return {}
	var multis: Array[MultiMesh] = []
	for ref: WeakRef in entry.multis:
		var multi: MultiMesh = ref.get_ref()
		if multi==null:
			return {}
		multis.append(multi)
	return {"texture":texture,"multis":multis}

static func _prune_and_count() -> int:
	var total: int = 0
	for key: String in _entries.keys():
		var live: int = 0
		for resource: Dictionary in _entries[key].resources:
			if resource.ref.get_ref()!=null:
				live += int(resource.bytes)
		if live==0:
			_entries.erase(key)
		else:
			total += live
	return total

static func _strip_bytes(count: int) -> int:
	# Conservative raw float32 position/UV and int32 index payload.
	return count*2*20+(count-1)*6*4

## Identical indexed topology to Ribbon._strip(), kept here to avoid a preload
## cycle when the avatar-specific publication path opts into this pool.
static func _strip(count: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i: int in count:
		vertices.append(Vector3(-0.5,float(i),0.0))
		vertices.append(Vector3(0.5,float(i),0.0))
		uvs.append(Vector2(float(i),-1.0))
		uvs.append(Vector2(float(i),1.0))
		if i>0:
			var j: int = i*2
			indices.append_array(PackedInt32Array([j-2,j,j-1,j-1,j,j+1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
