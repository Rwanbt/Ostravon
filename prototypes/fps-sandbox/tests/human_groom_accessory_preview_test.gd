extends SceneTree

const Preview = preload("res://systems/character/groom/rendering/guide_accessory_preview.gd")
const Backend = preload("res://systems/character/groom/rendering/guide_preview_backend.gd")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Tied = preload("res://systems/character/groom/editing/guide_tied_style.gd")
const Bun = preload("res://systems/character/groom/editing/guide_bun_style.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const EPSILON: float = 0.000002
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

func _record(members: Array[int], axis: Vector3, radius: float = 0.015) -> Dictionary:
	return {"name":"Fixture","kind":0,"members":members,"fraction":0.65,
		"radius_m":radius,"axis":axis,"color":Color("#a95f36")}

func _straight() -> PackedVector3Array:
	return PackedVector3Array([Vector3.ZERO,Vector3.UP*0.01,Vector3.UP*0.02,Vector3.UP*0.03])

func _test_fit() -> void:
	var rest: Dictionary = {0:_straight(),1:_straight()}
	var posed: Dictionary = {0:rest[0],1:Transform3D(Basis.IDENTITY,Vector3.RIGHT*0.01)*rest[1]}
	var record: Dictionary = _record([0,1],Vector3.UP)
	var fit: Dictionary = Preview.fit(record,rest,posed,Basis.IDENTITY)
	expect(fit.valid and fit.center.is_equal_approx(Vector3(0.005,0.02,0)),"Arc handle centroid")
	expect(absf(fit.max_radial_m-0.005)<EPSILON and fit.max_plane_m<EPSILON,"Projected residuals")
	record.radius_m = 0.005-0.000001
	expect(Preview.fit(record,rest,posed,Basis.IDENTITY).valid,"Radial rounding within two micrometres")
	record.radius_m = 0.005-0.000003
	expect(not Preview.fit(record,rest,posed,Basis.IDENTITY).valid,"Radial error beyond two micrometres rejected")
	record.radius_m = 0.004
	posed[1] = Transform3D(Basis.IDENTITY,Vector3.UP*0.002002)*rest[1]
	expect(Preview.fit(record,rest,posed,Basis.IDENTITY).valid,"Plane rounding within two micrometres")
	posed[1] = Transform3D(Basis.IDENTITY,Vector3.UP*0.002006)*rest[1]
	expect(not Preview.fit(record,rest,posed,Basis.IDENTITY).valid,"Plane error beyond two micrometres rejected")
	posed[1] = Transform3D(Basis.IDENTITY,Vector3.RIGHT*0.01)*rest[1]
	record.radius_m = 0.004
	fit = Preview.fit(record,rest,posed,Basis.IDENTITY)
	expect(not fit.valid and fit.reason=="radial_outside_opening","Radially stale fit rejected")
	record.radius_m = 0.015
	posed[1] = Transform3D(Basis.IDENTITY,Vector3.UP*0.02)*rest[1]
	fit = Preview.fit(record,rest,posed,Basis.IDENTITY)
	expect(not fit.valid and fit.reason=="plane_outside_band","Axially stale fit rejected")
	posed.erase(1)
	expect(Preview.fit(record,rest,posed,Basis.IDENTITY).reason=="missing_or_invalid_guides","Missing guide diagnosed")
	posed[1] = PackedVector3Array([Vector3.ZERO,Vector3.UP])
	expect(not Preview.fit(record,rest,posed,Basis.IDENTITY).valid,"Mismatched posed sampling rejected")
	var instances: Array[MeshInstance3D] = []
	for kind: int in 3:
		record.kind = kind
		var instance: MeshInstance3D = Preview.make_node(record)
		if expect(instance!=null and instance.mesh!=null,"Kind %d has a mesh"%kind):
			instances.append(instance)
			expect(instance.material_override.albedo_color==record.color,"Authored color on kind %d"%kind)
	if instances.size()==3:
		expect(instances[0].mesh is TorusMesh and instances[1].mesh is TorusMesh and instances[2].mesh is ArrayMesh,"Clip has a distinct open geometry")
		expect(instances[0].mesh.get_aabb().size.y<instances[1].mesh.get_aabb().size.y,"Scrunchie thicker than elastic")
	for instance: MeshInstance3D in instances:
		instance.free()

func _closest_pair(backend: Backend) -> Array[int]:
	var positions: PackedVector3Array = backend.root_set.evaluate(backend.body).positions
	var closest: float = INF
	var pair: Array[int] = []
	for id: int in range(1,positions.size()):
		var distance: float = positions[id].distance_squared_to(positions[0])
		if distance<closest:
			closest = distance
			pair = [0,id]
	return pair

func _test_backend() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var backend := Backend.new()
	var appearance := Appearance.new(backend)
	var dna := DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna),"Bind actual canonical human"):
		model.free()
		return
	var pair: Array[int] = _closest_pair(backend)
	var guides := Set.new()
	dna.groom.curves = guides
	var rest: PackedVector3Array = _straight()
	if not expect(guides.replace_batch({pair[0]:rest,pair[1]:rest}) and appearance.apply_hair(dna),"Real follicle-local curves"):
		model.free()
		return
	var index: int = Gather.handle_index(rest,0.65)
	var separation: Vector3 = backend.posed_curves[pair[1]][index]-backend.posed_curves[pair[0]][index]
	var posed_axis: Vector3 = Vector3.UP.slide(separation.normalized()).normalized()
	if posed_axis.is_zero_approx():
		posed_axis = Vector3.RIGHT.slide(separation.normalized()).normalized()
	var axis: Vector3 = backend.accessory_rest_axis(posed_axis)
	var record: Dictionary = _record(pair,axis,0.02)
	if not expect(guides.replace_batch({},{},null,{7:record}) and appearance.apply_hair(dna),"Publish persistent accessory"):
		model.free()
		return
	var helper: Preview = backend.accessory_preview
	var neutral: Dictionary = helper.fit_status[7]
	if not expect(neutral.valid and helper.nodes.has(7) and helper.nodes[7].visible,"Actual neutral fit: "+str(neutral)):
		model.free()
		return
	var instance: MeshInstance3D = helper.nodes[7]
	var mesh: Mesh = instance.mesh
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	var head_index: int = skeleton.find_bone(&"head")
	var initial: Transform3D = appearance.pose_frame().skin_transform(&"head")
	var original: Quaternion = skeleton.get_bone_pose_rotation(head_index)
	skeleton.set_bone_pose_rotation(head_index,original*Quaternion(Vector3.UP,0.45))
	skeleton.force_update_all_bone_transforms()
	var current: Transform3D = appearance.pose_frame().skin_transform(&"head")
	appearance.publish_pose()
	var rotated: Dictionary = helper.fit_status[7]
	var motion: Transform3D = current*initial.affine_inverse()
	expect(rotated.valid and instance.visible and instance.mesh==mesh,"Actual rigid pose keeps fit and mesh")
	expect(rotated.center.distance_to(motion*neutral.center)<EPSILON,"Centroid follows real head pose")
	expect(rotated.axis.distance_to(motion.basis*neutral.axis)<EPSILON,"Axis follows real head pose")
	expect(rotated.transform.basis.x.distance_to(motion.basis*neutral.transform.basis.x)<EPSILON,"Clip roll frame follows rigid head pose")
	expect(backend.accessory_rest_axis(rotated.axis).distance_to(axis)<EPSILON,"Inverse axis conversion")
	backend.set_accessories_suppressed(true)
	expect(not instance.visible and helper.fit_status[7].valid and guides.accessories().has(7),"Draft suppression changes visibility only")
	backend.set_accessories_suppressed(false)
	expect(instance.visible,"Return to persistent view")
	var changed := PackedVector3Array([Vector3.ZERO,Vector3.UP*0.01,Vector3(0.2,0.02,0),Vector3(0.3,0.03,0)])
	expect(guides.replace(pair[1],changed) and appearance.apply_hair(dna),"Sculpted curve published")
	expect(not helper.fit_status[7].valid and not instance.visible and guides.accessories().has(7),"Stale after sculpt hidden, record preserved")
	expect(guides.replace(pair[1],rest) and appearance.apply_hair(dna) and instance.visible,"Restore valid fit")
	var selected: Array[int] = [pair[0]]
	if expect(backend.enable_simulation(dna.groom,selected),"Start partial CPU simulation"):
		expect(not helper.fit_status[7].valid and helper.fit_status[7].reason=="simulation_not_qualified" and not instance.visible,"No partial simulation accessory claim")
		backend.stop_simulation()
		expect(helper.fit_status[7].valid and instance.visible,"Restore authored fit after simulation")
	expect(guides.replace_batch({},{},null,{}) and appearance.apply_hair(dna),"Delete accessory")
	expect(helper.fit_status.is_empty() and helper.nodes.is_empty() and not is_instance_valid(instance),"Deleted node released")
	skeleton.set_bone_pose_rotation(head_index,original)
	skeleton.force_update_all_bone_transforms()
	appearance.publish_pose()
	_test_authored_group(backend,false)
	_test_authored_group(backend,true)
	model.free()

func _test_authored_group(backend: Backend, bun: bool) -> void:
	# Same nine canonical follicles and straight source fixture as the studio demos.
	var ids: Array[int] = [323,95,613,572,62,661,150,385,546]
	var length: float = 0.5 if bun else 0.32
	var edges: int = 63 if bun else 48
	var fraction: float = 0.4 if bun else 0.45
	var direction: Vector3 = Vector3(0,-0.62,-0.78).normalized()
	var data: Dictionary = {"sources":{},"frames":{}}
	var pins: Vector3 = Vector3.ZERO
	for id: int in ids:
		var frame: Transform3D = backend.follicle_frame(id)
		var axis: Vector3 = frame.basis.inverse()*direction
		var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*(length/edges)])
		for edge: int in range(2,edges+1):
			points.append(points[-1]+axis*(length/edges))
		data.sources[id] = points
		data.frames[id] = frame
		pins += frame*points[1]/float(ids.size())
	var center: Vector3 = Gather.centroid(data.sources,data.frames,fraction)
	var target: Vector3 = pins.lerp(center,0.945 if bun else 0.9)
	var result: Dictionary
	if bun:
		result = Bun.style(data,target,direction,fraction,0.004,0.037)
	else:
		result = Tied.style(data,target,direction,fraction,0.004)
	if not expect(not result.is_empty(),"Authored 4mm canonical %s kernel"%("bun" if bun else "ponytail")):
		return
	var posed: Dictionary = {}
	for id: int in ids:
		posed[id] = data.frames[id]*result.changes[id]
	var record: Dictionary = _record(ids,direction,0.004)
	record.fraction = fraction
	var fit: Dictionary = Preview.fit(record,result.changes,posed,Basis.IDENTITY)
	expect(fit.valid and fit.center.distance_to(target)<EPSILON,"4mm authored fit matches ring center: "+str(fit))
	print("Authored 4mm ", "bun" if bun else "ponytail"," radial=",fit.max_radial_m," plane=",fit.max_plane_m)

func _run() -> void:
	_test_fit()
	_test_backend()
	print("Human groom accessory preview: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
