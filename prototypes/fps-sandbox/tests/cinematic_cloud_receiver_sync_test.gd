extends SceneTree
const Receivers=preload("res://systems/lighting/cinematic_cloud_receivers.gd")

class Source:
	extends RefCounted
	var active:=true
	var _terrain_material:ShaderMaterial

func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	var stage:=Node3D.new()
	var details:=Node3D.new()
	root.add_child(stage)
	root.add_child(details)
	var originals:Array[Material]=[]
	for i in 23:
		var node:=MeshInstance3D.new()
		node.mesh=BoxMesh.new()
		var original:=StandardMaterial3D.new()
		original.albedo_color=Color(float(i)/23.0,0.3,0.4)
		originals.append(original)
		node.material_override=original
		stage.add_child(node)
	var adapter:=Receivers.new()
	if not adapter.attach(stage,details) or adapter.state().variants!=23:
		quit(1)
		return
	var source:=Source.new()
	source._terrain_material=adapter._variants.values()[0].duplicate() as ShaderMaterial
	var tex:=ImageTexture.create_from_image(Image.create(2,2,false,Image.FORMAT_R8))
	source._terrain_material.set_shader_parameter("cloud_projection",tex)
	source._terrain_material.set_shader_parameter("cloud_cached_projection",true)
	source._terrain_material.set_shader_parameter("cloud_phase",Vector2(0.2,0.4))
	source._terrain_material.set_shader_parameter("cloud_shadow_strength",0.85)
	adapter.update(source)
	var checks:Dictionary={"initial_sync":_matches(adapter,source)}
	source._terrain_material.set_shader_parameter("cloud_phase",Vector2(0.7,0.9))
	source._terrain_material.set_shader_parameter("cloud_projection",null)
	source._terrain_material.set_shader_parameter("cloud_cached_projection",false)
	adapter.update(source)
	checks["changed_sync"]=_matches(adapter,source)
	var old_us:=0
	var new_us:=0
	# Compare both algorithms on stable parameters, alternate order to reduce
	# timing bias. This is a headless CPU microbenchmark, not a game frame time.
	for repeat in 4:
		for algorithm in ([0,1] if repeat%2==0 else [1,0]):
			var start:=Time.get_ticks_usec()
			for i in 1000:
				if algorithm==0: _old_update(adapter,source)
				else: adapter.update(source)
			if algorithm==0: old_us+=Time.get_ticks_usec()-start
			else: new_us+=Time.get_ticks_usec()-start
	adapter.restore()
	var restored:=true
	for i in originals.size(): restored=restored and stage.get_child(i).material_override==originals[i]
	checks["restored"]=restored and adapter._synced_values.is_empty()
	checks["reattach"]=adapter.attach(stage,details)
	adapter.update(source)
	checks["reattach_sync"]=_matches(adapter,source)
	adapter.restore()
	print("RECEIVER SYNC ",checks," old_us_per_update=",old_us/4000.0," new_us_per_update=",new_us/4000.0)
	var failed:=checks.values().count(false)
	print("Receiver sync: %d passed, %d failed" % [checks.size()-failed,failed])
	quit(0 if failed==0 else 1)

func _matches(adapter:RefCounted,source:Source)->bool:
	for variant in adapter._variants.values():
		for key in Receivers.CLOUD_KEYS:
			if variant.get_shader_parameter(key)!=source._terrain_material.get_shader_parameter(key): return false
	return true

func _old_update(adapter:RefCounted,source:Source)->void:
	for variant in adapter._variants.values():
		for key in Receivers.CLOUD_KEYS:
			var value:Variant=source._terrain_material.get_shader_parameter(key)
			if variant.get_shader_parameter(key)!=value: variant.set_shader_parameter(key,value)
