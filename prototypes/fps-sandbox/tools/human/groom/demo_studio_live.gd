extends SceneTree
## Explicit visual demonstration using the actual lab mouse input handlers.
## Stops automatically after the tour, leaving the lab open for manual editing.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
var lab: Control
var output: String
var failed: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.title = "Ostravon · Groom Studio · démonstration"
	root.size = Vector2i(1280,720)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		printerr("DEMO startup failed: ",lab.status.text)
		quit(1)
		return
	root.grab_focus()
	await _hold("01 · implantation et cheveux lisses", "01-straight", 1.5)
	lab.preview.view("Top")
	await _hold("02 · vue de dessus, implantation des guides", "02-top", 1.5)
	lab.preview.view("Left")
	await _hold("03 · profil avant coiffage", "03-profile", 0.8)
	for index: int in [0,1,2,3]:
		var contact: Vector2 = _contact()
		var before: Dictionary = lab.identity.groom.to_dictionary()
		lab.select_tool(index)
		if contact.is_finite():
			await _stroke(contact,Vector2(45,-25) if index==1 else Vector2(30,18),index)
		var changed: bool = lab.identity.groom.to_dictionary()!=before
		failed += int(not changed)
		print("DEMO tool ",index," changed=",changed)
		await _hold(["04 · peigne","05 · saisie","06 · coupe","07 · allongement continu"][index],"tool-%d"%index,0.8)
		if index==2 and changed:
			lab.undo()
			print("DEMO cut undo exact=",lab.identity.groom.to_dictionary()==before)
			await _hold("06b · annulation de la coupe","undo",0.7)
	lab.profile_menu.select(6)
	lab.length_slider.value = 0.12
	if not lab.generate_groom():
		failed += 1
	await _hold("08 · boucles 3C", "08-curls", 1.5)
	lab.profile_menu.select(0)
	lab.length_slider.value = 0.32
	lab.generate_groom()
	lab.preview.view("Left")
	await _hold("09 · cheveux longs au repos", "09-long-rest", 1.0)
	lab.sim_count.select(1)
	lab.sim_toggle.button_pressed = true
	await _hold("10 · gravité et contacts (4 guides)", "10-physics", 2.8)
	if lab.backend.simulating():
		print("DEMO static metrics ",lab.backend.dynamics.metrics(lab.backend.colliders))
		lab.motion_toggle.button_pressed = true
		await _hold("11 · mouvement de tête et inertie", "11-motion", 2.8)
		if lab.backend.simulating():
			print("DEMO motion metrics ",lab.backend.dynamics.metrics(lab.backend.colliders))
		lab.sim_toggle.button_pressed = false
	else:
		failed += 1
		printerr("DEMO simulation unavailable")
	lab.preview.view("Front")
	lab.status.text = "Démonstration terminée · %d outils en échec · atelier libre."%failed
	root.title = "Ostravon · Groom Studio"
	print("DEMO COMPLETE failures=",failed)

func _contact() -> Vector2:
	for id: int in lab.backend.posed_curves:
		var points: PackedVector3Array = lab.backend.posed_curves[id]
		var point: Vector2 = lab.preview.camera.unproject_position(lab.backend.body.to_global(points[points.size()/2]))
		var hits: Dictionary = lab._hits(point)
		if hits.has(id) and hits[id].falloff>0.5:
			return point
	return Vector2.INF

func _stroke(contact: Vector2, delta: Vector2,index: int) -> void:
	var scale: Vector2 = lab.preview.container.size/Vector2(lab.preview.viewport.size)
	var start: Vector2 = contact*scale
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = start
	lab._view_input(press)
	if index<2:
		for i: int in range(1,7):
			var motion := InputEventMouseMotion.new()
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			motion.position = start+delta*scale*float(i)/6.0
			motion.relative = delta*scale/6.0
			lab._view_input(motion)
			await create_timer(0.10).timeout
	if index==3:
		lab.growth_rate_slider.value = 0.18
		await create_timer(0.9).timeout
		print("DEMO growth cm=",lab.brush.growth_max_m*100.0)
	press.pressed = false
	press.position = start+delta*scale
	lab._view_input(press)

func _hold(message: String, filename: String, duration: float) -> void:
	lab.status.text = "DÉMONSTRATION  /  "+message
	print("DEMO ",message)
	await create_timer(duration).timeout
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image==null or image.save_png(output.path_join(filename+".png"))!=OK:
		failed += 1
