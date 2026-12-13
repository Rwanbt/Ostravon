extends SceneTree
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _run() -> void:
	var gallery = load("res://labs/material_lab/relief_budget_gallery.tscn").instantiate()
	root.add_child(gallery)
	await process_frame
	_expect(gallery.field.patches.size()==36,"Gallery builds bounded grid")
	for i in 4:
		gallery._process(0.25)
	_expect(gallery.field.active_count>0 and gallery.field.submitted_triangles<=300000,"Budget and camera update")
	_expect(gallery.status.text.contains("300000") and gallery.status.text.contains("cache"),"Metrics exposed")
	gallery.cap.value=72
	gallery._process(0.016)
	_expect(gallery.field.active_count==0 and gallery.field.submitted_triangles==72,"Flat-only UI budget")
	gallery.cap.value=500000
	gallery.profile.select(1)
	gallery._rebuild()
	for i in 4:
		gallery._process(0.25)
	_expect(gallery.field.mesh_triangles==131072 and gallery.field.submitted_triangles<=500000,"Uniform profile")
	gallery.material_select.select(1)
	gallery._rebuild()
	for i in 4:
		gallery._process(0.25)
	_expect(is_equal_approx(gallery.field.rotation_degrees.x,90.0) and gallery.field.active_count>0,"Brick wall mode")
	gallery.height.value=15
	gallery._process(0.016)
	_expect(gallery.field.active_count==0 and gallery.field.cache.stats()["leases"]==0,"Far camera detaches geometry")
	gallery.field.cache.trim_idle()
	_expect(gallery.field.cache.stats()["entries"]==0,"Idle trim")
	gallery.review_root="user://missing-budget-review"
	gallery._rebuild()
	_expect(gallery.field.patches.is_empty() and gallery.status.text.begins_with("Aucun"),"Missing candidates fail closed")
	gallery.queue_free()
	await process_frame
	print("Relief budget gallery: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
