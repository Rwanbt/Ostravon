extends SceneTree

const Store = preload("res://systems/character/groom/rendering/avatar_lod_package_store.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _source(count: int, reverse: bool = false, points: int = 64) -> Dictionary:
	var source: Dictionary = {"curves":{},"width_scales":{},"parents":{},"pin_fractions":{},"radius":0.00004,"visual_scale":1.0}
	for j: int in count:
		var i: int = count-1-j if reverse else j
		var id: int = i*3+13
		var root_position := Vector3((i%64)*0.001,1.6,(i/64)*0.001)
		var line := PackedVector3Array()
		for k: int in points:
			var t: float = float(k)/(points-1)
			line.append(root_position+Vector3(0.005*t*t,0.12*t,0.0))
		if i==count-1:
			for k: int in points:
				var angle: float = float(k)*TAU/6.0
				line[k] = root_position+Vector3(0.0015*cos(angle),k*0.0004,0.0015*sin(angle))
		source.curves[id] = line
		source.parents[id] = 767 if i==count-1 else i%16
		if i%3!=0:
			source.width_scales[id] = 0.25+float(i%4)*0.25
	return source

func _same(a: Dictionary,b: Dictionary) -> bool:
	for key: String in ["ids","curves","parents","width_scales","pin_fractions","level","source_fibers","fibers","budget","mandatory","source_points","selected_source_points","points","coarsened_fibers","unsafe_fibers","pinned_fibers","density"]:
		if a.get(key)!=b.get(key):
			return false
	return is_equal_approx(a.max_error_m,b.max_error_m) and is_equal_approx(a.max_relative_length_error,b.max_relative_length_error)

func _run() -> void:
	var source: Dictionary = _source(256)
	var before: PackedByteArray = var_to_bytes(source)
	var key: PackedByteArray = Store.key_for(source)
	expect(key.size()==32 and key==Store.key_for(_source(256,true)),"Stable exact key under insertion order")
	var mid: Dictionary = Lod.select(source,Lod.MID)
	var far: Dictionary = Lod.select(source,Lod.FAR)
	var data: PackedByteArray = Store.encode(source,mid,far)
	var loaded: Dictionary = Store.decode(source,data)
	if expect(not loaded.is_empty(),"Decode sparse source IDs"):
		expect(_same(mid,loaded[Lod.MID]) and _same(far,loaded[Lod.FAR]),"All selection geometry and metrics exact")
		expect(loaded[Lod.FAR].curves.has(778) and loaded[Lod.FAR].curves[778].size()==64,"Protected tight coil unchanged")
	expect(var_to_bytes(source)==before,"Immutable source")
	expect(data==Store.encode(_source(256,true),mid,far),"Deterministic binary")
	expect(data.size()<20000,"Compact index-only package")
	var stale: Dictionary = source.duplicate(true)
	var id: int = source.curves.keys()[0]
	var line: PackedVector3Array = stale.curves[id]
	line[3].x += 0.000001
	stale.curves[id] = line
	expect(Store.key_for(stale)!=key and Store.decode(stale,data).is_empty(),"Exact geometry change invalidates")
	for field: String in ["radius","visual_scale"]:
		stale = source.duplicate(true)
		stale[field] *= 1.01
		expect(Store.key_for(stale)!=key,"Key includes "+field)
	stale = source.duplicate(true)
	stale.parents[id] = 19
	expect(Store.decode(stale,data).is_empty(),"Parent change invalidates")
	stale = source.duplicate(true)
	stale.width_scales[id] = 1.0
	expect(Store.decode(stale,data).is_empty(),"Width presence invalidates")
	stale = source.duplicate(true)
	stale.pin_fractions[id] = [0.5]
	expect(Store.key_for(stale).is_empty() and Store.decode(stale,data).is_empty(),"Pinned source unsupported")
	stale = source.duplicate(true)
	stale.color = Color.RED
	expect(Store.key_for(stale)==key,"Material-independent key")
	var bad: PackedByteArray = data.duplicate()
	bad[Store.HEADER+5] ^= 1
	expect(Store.decode(source,bad).is_empty(),"Checksum catches damage")
	bad = data.duplicate()
	bad.encode_u32(Store.HEADER,0)
	expect(Store.decode(source,_resign(bad)).is_empty(),"Even rechecksummed invalid ID rejected")
	bad = data.duplicate()
	bad[Store.HEADER+5] = 1
	expect(Store.decode(source,_resign(bad)).is_empty(),"Invalid endpoint rejected")
	bad = data.duplicate()
	bad.encode_u32(40,1)
	expect(Store.decode(source,_resign(bad)).is_empty(),"Invalid count rejected")
	expect(Store.decode(source,data.slice(0,data.size()-1)).is_empty(),"Truncated package rejected")
	var malformed: Dictionary = mid.duplicate(true)
	malformed.width_scales[malformed.ids[0]] = 0.1
	expect(Store.encode(source,malformed,far).is_empty(),"Reject width override")
	malformed = mid.duplicate(true)
	var retained_id: int = malformed.ids[0]
	var changed: PackedVector3Array = malformed.curves[retained_id]
	changed[1].x += 0.000001
	malformed.curves[retained_id] = changed
	expect(Store.encode(source,malformed,far).is_empty(),"Reject non-source knot")
	var path: String = "user://avatar-lod-test-"+str(Time.get_ticks_usec())+".bin"
	expect(Store.save_slot(path,source,mid,far) and not Store.load_slot(path,source).is_empty(),"Atomic file roundtrip")
	expect(not Store.save_slot(path,source,malformed,far) and not Store.load_slot(path,source).is_empty(),"Failed save preserves valid slot")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_benchmark()
	print("Avatar LOD package: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _resign(data: PackedByteArray) -> PackedByteArray:
	var payload: PackedByteArray = data.slice(0,data.size()-Store.CHECKSUM)
	payload.append_array(Store._sha(payload))
	return payload

func _benchmark() -> void:
	var source: Dictionary = _source(6144,false,32)
	var started: int = Time.get_ticks_usec()
	var mid: Dictionary = Lod.select(source,Lod.MID)
	var far: Dictionary = Lod.select(source,Lod.FAR)
	var select_ms: float = (Time.get_ticks_usec()-started)/1000.0
	started = Time.get_ticks_usec()
	var data: PackedByteArray = Store.encode(source,mid,far)
	var encode_ms: float = (Time.get_ticks_usec()-started)/1000.0
	started = Time.get_ticks_usec()
	var loaded: Dictionary = Store.decode(source,data)
	var decode_ms: float = (Time.get_ticks_usec()-started)/1000.0
	expect(not loaded.is_empty() and _same(mid,loaded[Lod.MID]) and _same(far,loaded[Lod.FAR]),"6144-fiber maximum roundtrip")
	print("LOD package max fixture bytes=",data.size()," select_ms=",select_ms," encode_ms=",encode_ms," decode_ms=",decode_ms)
	source.curves[99999] = source.curves.values()[0]
	expect(Store.key_for(source).is_empty(),"Reject over-cap source")
