extends RefCounted
## Local review physics only. Exact authored volumes, no triangle-mesh collision.
## Passage root may be off-tree; all source bounds converted to root-local metres.
## Call once for the active passage, not hidden comparison stages.

const NAME := "PlayableCollision"
const LAYER := 1
const TOL := 0.002
const BOUNDARY_HEIGHT := 3.0
const BOUNDARY_THICKNESS := 0.20

static func _bounds(node: MeshInstance3D, root: Node3D) -> AABB:
	var xform := Transform3D.IDENTITY
	var current: Node3D = node
	while current != root:
		xform = current.transform*xform
		current = current.get_parent() as Node3D
		if current==null:
			return AABB()
	return xform*node.mesh.get_aabb()

static func _spec(list: Array, kind: String, center: Vector3, size: Vector3) -> void:
	list.append({"kind":kind,"bounds":AABB(center-size*0.5,size)})

## Exact coarse authored mesh envelopes from Passage.build.
## Duplicate node names are intentionally not used as identity.
static func specifications() -> Array:
	var s: Array = []
	_spec(s,"ground",Vector3(0,-0.12,2),Vector3(15,.22,18))
	_spec(s,"walkway",Vector3(0,.065,.505),Vector3(9.6,.16,1.91))
	_spec(s,"walkway",Vector3(0,.065,1.775),Vector3(9.6,.16,.15))
	for x: float in [-4.575,4.575]:
		_spec(s,"walkway",Vector3(x,.065,1.58),Vector3(.45,.16,.24))
	_spec(s,"wall",Vector3(0,2.1,-1.7),Vector3(9.6,4.2,.35))
	for x: float in [-4.78,4.78]:
		_spec(s,"wall",Vector3(x,2.1,2),Vector3(.30,4.2,7.7))
	_spec(s,"canopy",Vector3(0,4.18,-.3),Vector3(10,.24,4.4))
	for x: float in [-4.45,-2.75,2.75,4.45]:
		_spec(s,"pier",Vector3(x,2.05,1.8),Vector3(.30,4.1,.33))
		_spec(s,"pier_base",Vector3(x,.11,1.8),Vector3(.46,.22,.50))
	for x: float in [-3.15,3.15]:
		_spec(s,"overhead_beam",Vector3(x,3.93,-.3),Vector3(.23,.28,4.35))
	for x: float in [-2.5,2.5]:
		_spec(s,"door_jamb",Vector3(x,1.56,-1.41),Vector3(.16,3.12,.23))
	_spec(s,"door_back",Vector3(0,1.50,-1.36),Vector3(4.83,2.98,.15))
	for x: float in [-1.21,1.21]:
		_spec(s,"door",Vector3(x,1.51,-1.20),Vector3(2.39,2.87,.14))
	_spec(s,"threshold",Vector3(0,.165,-1.0),Vector3(4.85,.045,.42))
	for x: float in [-3.53,3.53]:
		_spec(s,"cabinet",Vector3(x,1.30,-1.27),Vector3(1.42,2.25,.36))
		_spec(s,"cabinet_panel",Vector3(x,1.30,-1.04),Vector3(1.31,2.12,.085))
		_spec(s,"cabinet_handle",Vector3(x+.48,1.0,-.93),Vector3(.07,.24,.07))
	_spec(s,"drain_channel",Vector3(0,.025,1.58),Vector3(8.7,.035,.24))
	for i: int in 72:
		_spec(s,"grate",Vector3(-4.25+i*.12,.1325,1.58),Vector3(.035,.025,.22))
	for x: float in [-4.1,4.1]:
		_spec(s,"bollard_base",Vector3(x,.05,3.1),Vector3(.23,.10,.23))
		_spec(s,"bollard",Vector3(x,.54,3.1),Vector3(.154,.88,.154))
	for x: float in [-4.60,4.60]:
		for z: float in [-.2,1.3,2.8]:
			_spec(s,"side_panel",Vector3(x,1.55,z),Vector3(.09,1.28,1.1))
		_spec(s,"side_rail",Vector3(x*.97,.65,1.2),Vector3(.10,.10,5.4))
	return s

static func _matches(a: AABB,b: AABB) -> bool:
	return a.position.distance_to(b.position)<=TOL and a.size.distance_to(b.size)<=TOL

static func _shape(body: StaticBody3D, kind: String, bounds: AABB) -> void:
	var collider := CollisionShape3D.new()
	collider.name=kind
	var shape := BoxShape3D.new()
	shape.size=bounds.size
	collider.shape=shape
	collider.position=bounds.get_center()
	body.add_child(collider,true)

static func _fail(errors: Array) -> Dictionary:
	return {"ok":false,"shape_count":0,"body_count":0,"counts":{},"errors":errors}

static func attach(root: Node3D) -> Dictionary:
	if root==null:
		return _fail(["Missing passage root"])
	var previous:=root.get_node_or_null(NAME)
	if previous!=null:
		if previous.has_meta("collision_report"):
			return previous.get_meta("collision_report").duplicate(true)
		return _fail(["Collision child name already occupied"])
	var candidates: Array[AABB] = []
	for n: Node in root.find_children("*","MeshInstance3D",true,false):
		var mesh_node := n as MeshInstance3D
		if mesh_node.mesh!=null:
			candidates.append(_bounds(mesh_node,root))
	var errors: Array = []
	var matched: Array = []
	var used := {}
	for spec: Dictionary in specifications():
		var found := -1
		for i: int in candidates.size():
			if _matches(candidates[i],spec.bounds):
				if found>=0:
					errors.append("Ambiguous authored volume: "+str(spec))
					break
				found=i
		if found<0:
			errors.append("Missing authored volume: "+str(spec))
		elif used.has(found):
			errors.append("Reused authored volume: "+str(spec))
		else:
			used[found]=true
			matched.append({"kind":spec.kind,"bounds":candidates[found]})
	if not errors.is_empty():
		return _fail(errors)
	var group := Node3D.new()
	group.name=NAME
	var body := StaticBody3D.new()
	body.name="Architecture"
	body.collision_layer=LAYER
	body.collision_mask=0
	group.add_child(body)
	var counts := {}
	var grate_bounds := AABB()
	var grate_count := 0
	var ground := AABB()
	for entry: Dictionary in matched:
		var kind: String=entry.kind
		var b: AABB=entry.bounds
		if kind=="grate":
			grate_bounds=b if grate_count==0 else grate_bounds.merge(b)
			grate_count+=1
			continue
		if kind=="ground":
			ground=b
		_shape(body,kind,b)
		counts[kind]=int(counts.get(kind,0))+1
	# Grate bars have sub-foot gaps; one support box across their exact
	# outer envelope is a deliberate player collision approximation.
	# No overlapping walkway slab or raised channel collision.
	_shape(body,"GrateSupport",grate_bounds)
	counts["grate_support"]=1
	# Invisible perimeter outside the finite ground, not inside the passage.
	# A player can explore the forecourt without walking off the review mesh.
	var boundary := StaticBody3D.new()
	boundary.name="ReviewBoundary"
	boundary.collision_layer=LAYER
	boundary.collision_mask=0
	group.add_child(boundary)
	var top := ground.end.y
	var h := BOUNDARY_HEIGHT
	var t := BOUNDARY_THICKNESS
	var y := top+h*.5
	for x: float in [ground.position.x-t*.5,ground.end.x+t*.5]:
		_shape(boundary,"Edge",AABB(Vector3(x,y,ground.get_center().z)-Vector3(t,h,ground.size.z+2*t)*.5,Vector3(t,h,ground.size.z+2*t)))
	for z: float in [ground.position.z-t*.5,ground.end.z+t*.5]:
		_shape(boundary,"Edge",AABB(Vector3(ground.get_center().x,y,z)-Vector3(ground.size.x,h,t)*.5,Vector3(ground.size.x,h,t)))
	counts["boundary"]=4
	var report := {"ok":true,"shape_count":body.get_child_count()+boundary.get_child_count(),
		"body_count":2,"counts":counts,"errors":[],"authored_matches":matched.size(),
		"grate_bars":grate_count,"grate_support":grate_bounds,
		"ground_bounds":ground,"spawn":Vector3(0,top+.03,5.5)}
	group.set_meta("collision_report",report.duplicate(true))
	root.add_child(group)
	return report
