extends SceneTree

const Collision := preload("res://labs/material_lab/industrial_playable_collision.gd")
const Passage := preload("res://labs/material_lab/realism_industrial_passage.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,label: String) -> void:
	checks+=1
	failed+=int(not condition)
	print(("PASS " if condition else "FAIL ")+label)

func _texture(color: Color) -> ImageTexture:
	var im:=Image.create_empty(16,16,false,Image.FORMAT_RGBA8)
	im.fill(color)
	return ImageTexture.create_from_image(im)

func _library() -> Dictionary:
	var lib := {}
	for id: String in ["concrete_fine","concrete_cast","asphalt_road","aluminum_painted","steel_plate"]:
		var m:=ORMMaterial3D.new()
		m.albedo_texture=_texture(Color(.5,.5,.5))
		m.normal_texture=_texture(Color(.5,.5,1))
		m.orm_texture=_texture(Color(1,.8,0))
		m.normal_enabled=true
		m.ao_enabled=true
		m.uv1_scale=Vector3.ONE
		lib[id]={"material":m,"entry":{"pattern":"organic"},"depth":null}
	return lib

func _ray(a: Vector3,b: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))

func _run() -> void:
	var scene:=Passage.build(_library(),false,false)
	_expect(scene!=null,"Actual authored Passage geometry with disposable materials")
	if scene==null:
		quit(1)
		return
	var report:=Collision.attach(scene)
	print(report)
	_expect(report.ok,"All authored volumes matched")
	if not report.ok:
		scene.free()
		quit(1)
		return
	_expect(report.body_count==2 and report.shape_count<65,"Bounded primitive bodies and shapes")
	_expect(report.grate_bars==72 and report.counts.walkway==4 and report.counts.wall==3,"Exact drain/floor/wall inventory")
	_expect(Collision.attach(scene)==report,"Idempotent attach")
	root.add_child(scene)
	await physics_frame
	await physics_frame
	var rear:=_ray(Vector3(0,1,.6),Vector3(0,-1,.6))
	var drain:=_ray(Vector3(0,1,1.58),Vector3(0,-1,1.58))
	var fore:=_ray(Vector3(0,1,5.5),Vector3(0,-1,5.5))
	_expect(not rear.is_empty() and absf(rear.position.y-.145)<.002,"Rear walkway surface")
	_expect(not drain.is_empty() and absf(drain.position.y-.145)<.002,"Grate support at actual top")
	_expect(not fore.is_empty() and absf(fore.position.y+.01)<.002,"Forecourt ground")
	var architecture:=scene.get_node("PlayableCollision/Architecture")
	var clear:=true
	for shape: CollisionShape3D in architecture.get_children():
		if String(shape.name).begins_with("walkway"):
			var box: BoxShape3D=shape.shape
			var a:=AABB(shape.position-box.size*.5,box.size)
			clear=clear and not a.has_point(Vector3(0,.10,1.58))
	_expect(clear,"No walkway slab overlaps drain")
	var door:=_ray(Vector3(0,1.5,0),Vector3(0,1.5,-2))
	var pier:=_ray(Vector3(2.75,1,2.5),Vector3(2.75,1,1))
	var cabinet:=_ray(Vector3(3.53,1.3,0),Vector3(3.53,1.3,-1.5))
	var bollard:=_ray(Vector3(4.1,.5,4),Vector3(4.1,.5,2.5))
	_expect(not door.is_empty(),"Closed airlock blocks traversal")
	_expect(not pier.is_empty() and absf(pier.position.z-1.965)<.002,"Pier obstacle")
	_expect(not cabinet.is_empty() and cabinet.position.z> -1.05,"Cabinet panel obstacle")
	_expect(not bollard.is_empty() and absf(bollard.position.z-3.177)<.002,"Bollard obstacle")
	_expect(_ray(Vector3(0,1,5.5),Vector3(0,1,1)).is_empty(),"Central passage clear at body height")
	var edge:=_ray(Vector3(0,1,10),Vector3(0,1,12))
	_expect(not edge.is_empty() and absf(edge.position.z-11.0)<.002,"Perimeter prevents leaving ground")
	var side:=_ray(Vector3(0,1,2),Vector3(6,1,2))
	_expect(not side.is_empty(),"Side architecture blocks traversal")
	var missing:=Node3D.new()
	_expect(not Collision.attach(missing).ok and missing.get_child_count()==0,"Missing geometry fails without partial attachment")
	missing.free()
	scene.queue_free()
	await process_frame
	print("INDUSTRIAL COLLISION %d passed, %d failed" % [checks-failed,failed])
	quit(0 if failed==0 else 1)
