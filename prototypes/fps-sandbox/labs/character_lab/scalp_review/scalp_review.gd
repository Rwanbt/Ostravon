extends Control
## G1 review harness: roots visible without strands or scalp pigment.
const Preview=preload("res://labs/shared/human_preview_stage.gd")
const Appearance=preload("res://systems/character/human_appearance.gd")
const DNA=preload("res://systems/character/human_dna.gd")
const GuideReview=preload("res://labs/character_lab/scalp_review/guide_review.gd")
const Roots=preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
var preview: Preview=Preview.new()
var appearance: RefCounted=Appearance.new()
var identity: RefCounted=DNA.new()
var roots: Roots=Roots.new()
var markers: MultiMeshInstance3D
var root_toggle: CheckButton
var guide_toggle: CheckButton
var morph_menu: OptionButton
var guides: GuideReview=GuideReview.new()
var _fitted: Dictionary={}
var _length: float=0.12
var status: Label
var ready_for_review: bool=false

func _ready() -> void:
	var layout:=VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left=12
	layout.offset_right=-12
	layout.offset_top=10
	layout.offset_bottom=-10
	add_child(layout)
	var toolbar:=HBoxContainer.new()
	layout.add_child(toolbar)
	var title:=Label.new()
	title.text="GROOM STUDIO / SCALP REVIEW"
	toolbar.add_child(title)
	for direction: String in ["Front","Left","Right","Back","Top"]:
		var button:=Button.new()
		button.text=direction
		toolbar.add_child(button)
		button.pressed.connect(preview.view.bind(direction))
	var frame_button:=Button.new()
	frame_button.text="Frame head"
	toolbar.add_child(frame_button)
	frame_button.pressed.connect(_frame_head)
	root_toggle=CheckButton.new()
	root_toggle.text="Roots"
	root_toggle.button_pressed=true
	toolbar.add_child(root_toggle)
	var actions:=HBoxContainer.new()
	layout.add_child(actions)
	guide_toggle=CheckButton.new()
	guide_toggle.text="Guide preview"
	actions.add_child(guide_toggle)
	var lengths:=OptionButton.new()
	for text: String in ["12 cm","24 cm","40 cm"]:
		lengths.add_item(text)
	actions.add_child(lengths)
	lengths.item_selected.connect(_change_length)
	var comb_label:=Label.new()
	comb_label.text="Comb"
	actions.add_child(comb_label)
	for direction: String in ["Down","Left","Right","Back"]:
		var button:=Button.new()
		button.text=direction
		actions.add_child(button)
		button.pressed.connect(comb_guides.bind(direction))
	var reset:=Button.new()
	reset.text="Reset guides"
	actions.add_child(reset)
	reset.pressed.connect(_reset_guides)
	morph_menu=OptionButton.new()
	for label: String in ["Neutral","Short / wide","Tall / short head","Narrow / gender -0.7"]:
		morph_menu.add_item(label)
	actions.add_child(morph_menu)
	morph_menu.item_selected.connect(select_morph)
	status=Label.new()
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(status)
	preview.build(layout)
	preview.container.gui_input.connect(_camera_input)
	if not appearance.bind_model(preview.model) or not appearance.apply(identity):
		status.text="Human asset binding failed"
		return
	# Debug-only conservative bounds: prevent skinned import culling from hiding
	# the model during extreme morph and close-up reviews.
	for node: Node in preview.model.find_children("*","MeshInstance3D",true,false):
		var mesh: MeshInstance3D=node as MeshInstance3D
		if mesh.skin!=null:
			mesh.custom_aabb=AABB(Vector3(-2,-1,-2),Vector3(4,5,4))
	if not roots.load_canonical(appearance.body_mesh().mesh):
		status.text="Scalp sampling failed"
		return
	markers=MultiMeshInstance3D.new()
	var multimesh:=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	var sphere:=SphereMesh.new()
	sphere.radius=0.0015
	sphere.height=0.003
	sphere.radial_segments=8
	sphere.rings=4
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color=Color("#52dec2")
	sphere.material=material
	multimesh.mesh=sphere
	multimesh.instance_count=roots.weights.size()
	markers.multimesh=multimesh
	appearance.body_mesh().add_child(markers)
	root_toggle.toggled.connect(func(value: bool) -> void: markers.visible=value)
	guides.bind(appearance.body_mesh())
	guide_toggle.toggled.connect(func(value: bool) -> void: guides.node.visible=value)
	if not refresh_roots():
		status.text="Root evaluation failed"
		return
	_frame_head()
	ready_for_review=true
	status.text="768 candidate roots / 192 guide lines · provisional mask, no hair collision · RMB orbit / MMB pan / wheel zoom"

func refresh_roots() -> bool:
	var fitted: Dictionary=roots.evaluate(appearance.body_mesh())
	if fitted.is_empty():
		return false
	for i: int in roots.weights.size():
		markers.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,fitted.positions[i]+fitted.normals[i]*0.001))
	_fitted=fitted
	return guides.reset(_fitted,_length)

func _frame_head() -> void:
	if _fitted.is_empty():
		return
	var points: PackedVector3Array=_fitted.positions
	var bounds:=AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:
		bounds=bounds.expand(point)
	var center: Vector3=bounds.get_center()-Vector3(0,0.045,0)
	preview.frame(appearance.body_mesh().to_global(center),0.53,true)

func _camera_input(event: InputEvent) -> void:
	if preview.handle_input(event):
		preview.container.accept_event()


func _change_length(index: int) -> void:
	_length=[0.12,0.24,0.40][index]
	_reset_guides()

func _reset_guides() -> void:
	if not guides.reset(_fitted,_length):
		status.text="Guide construction failed"

func comb_guides(direction: String) -> void:
	var directions: Dictionary[String,Vector3]={"Down":Vector3.DOWN,"Left":Vector3.LEFT,"Right":Vector3.RIGHT,"Back":Vector3.FORWARD}
	if directions.has(direction) and not guides.comb(directions[direction]):
		status.text="Guide direction operation failed"

func select_morph(index: int) -> void:
	if index<0 or index>=morph_menu.item_count:
		return
	morph_menu.select(index)
	var variants: Array[Dictionary]=[{}, {"height":-0.8,"head_width":0.6}, {"height":0.8,"head_height":-0.45,"weight":0.45}, {"gender":-0.7,"head_width":-0.6}]
	identity=DNA.new()
	for key: String in variants[index]:
		if not identity.set_morph(key,variants[index][key]):
			status.text="Invalid morph fixture"
			return
	if not appearance.apply_anatomy(identity) or not refresh_roots():
		status.text="Morph fixture failed"
		return
	_frame_head()
