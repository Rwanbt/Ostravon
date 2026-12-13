extends SceneTree
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _run() -> void:
	var gallery = load("res://labs/material_lab/hybrid_relief_gallery.tscn").instantiate()
	root.add_child(gallery)
	await process_frame
	_expect(gallery.hybrid != null and gallery.patches.size()==2,"Two matched reference surfaces")
	if gallery.hybrid == null:
		quit(1)
		return
	_expect(gallery.hybrid.current_detail == HybridReliefPatch.Detail.GEOMETRY,"Near mode default")
	_expect(gallery.hybrid.segments==128,"Bounded default geometry")
	_expect(gallery.patches[0].material_override == gallery.hybrid.parallax_material,"Same maps, POM reference")
	_expect(gallery.stages[0]._camera.position.is_equal_approx(gallery.stages[1]._camera.position),"Matched camera")
	gallery.distance.value=3.0
	_expect(gallery.hybrid.current_detail==HybridReliefPatch.Detail.PARALLAX,"Distance selects POM")
	gallery.distance.value=13.0
	_expect(gallery.hybrid.current_detail==HybridReliefPatch.Detail.NORMAL,"Distance selects normal")
	gallery.detail.select(1)
	gallery._position_cameras()
	_expect(gallery.hybrid.current_detail==HybridReliefPatch.Detail.GEOMETRY,"Forced diagnostic mode")
	gallery.density.select(1)
	gallery._rebuild()
	_expect(gallery.hybrid.segments==256 and gallery.hybrid.triangle_count()==131072,"Higher density available")
	gallery.density.select(2)
	gallery._rebuild()
	_expect(gallery.hybrid != null and gallery.hybrid.segments==0 and gallery.hybrid.triangle_count()<131072,"Adaptive profile uses actual triangle count")
	gallery.detail.select(4)
	gallery.distance.value=1.8
	gallery._position_cameras()
	_expect(gallery.hybrid.progressive_active and gallery.hybrid.geometry_node.visible,"Progressive option uses geomorph shader")
	gallery.distance.value=13.0
	_expect(gallery.hybrid.progressive_active and gallery.hybrid.triangle_count()==2,"Progressive far mode")
	gallery.detail.select(1)
	gallery._position_cameras()
	_expect(not gallery.hybrid.progressive_active and gallery.hybrid.geometry_node.material_override==gallery.hybrid.native_material,"Forced mode leaves progressive shader")
	gallery.material_select.select(1)
	gallery._refresh_revisions()
	_expect(gallery.hybrid!=null and is_equal_approx(gallery.patches[1].rotation_degrees.x,90.0),"Brick wall shares floor geometry frame")
	gallery.review_root="user://nonexistent-hybrid-candidate-folder"
	gallery._refresh_revisions()
	_expect(gallery.hybrid==null and gallery.patches.is_empty() and gallery.status.text.begins_with("Aucun"),"Missing candidates fail closed")
	gallery.queue_free()
	await process_frame
	print("Hybrid gallery: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
