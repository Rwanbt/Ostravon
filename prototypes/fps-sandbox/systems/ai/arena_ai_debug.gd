class_name ArenaAiDebug
extends Node3D
## Developer-only overlay. No physics objects, no access to the true position
## of a hidden opponent. Disabled by default and updated at 5 Hz.
const COLORS := [Color(0.35, 0.85, 1.0), Color(1.0, 0.65, 0.2), Color(0.78, 0.52, 1.0)]
var enabled := false
var _session: ArenaTrainingSession
var _mesh := ImmediateMesh.new()
var _instance: MeshInstance3D
var _material := StandardMaterial3D.new()
var _labels: Array[Label3D] = []
var _elapsed := 0.0
var segment_count := 0


func setup(session: ArenaTrainingSession) -> void:
	_session = session
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_instance = MeshInstance3D.new()
	_instance.name = "AiRoutes"
	_instance.mesh = _mesh
	_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_instance)
	set_enabled(false)


func set_enabled(value: bool) -> void:
	enabled = value
	visible = value
	_elapsed = 0.2
	set_process(value)
	if not value:
		clear()


func clear() -> void:
	_mesh.clear_surfaces()
	segment_count = 0
	for label: Label3D in _labels:
		label.hide()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 0.2:
		return
	_elapsed = 0.0
	rebuild()


func rebuild() -> void:
	clear()
	if not enabled or not is_instance_valid(_session):
		return
	var segments: Array[Dictionary] = []
	for index in _session.bots.size():
		var bot := _session.bots[index]
		if not is_instance_valid(bot) or bot.combat.health <= 0.0:
			continue
		var color: Color = COLORS[index % COLORS.size()]
		var data := bot.debug_snapshot()
		var label := _label(index)
		label.text = "%s · %s\n%s · %s\n%s · %s" % [bot.body.name, data.tactic, data.role, data.action, data.order, data.style]
		label.modulate = color
		label.global_position = bot.body.global_position + Vector3.UP * 2.25
		label.show()
		var previous := bot.body.global_position + Vector3.UP * 0.12
		for point: Vector3 in data.route:
			var next := point + Vector3.UP * 0.12
			segments.append({"a": previous, "b": next, "color": color})
			previous = next
		# Link endpoint segment is an intent, not the physical flight curve.
		if data.link.size() == 2:
			segments.append({"a": data.link[0] + Vector3.UP * 0.2,
				"b": data.link[1] + Vector3.UP * 0.2, "color": Color(0.55, 1.0, 0.45)})
		if data.known:
			var point: Vector3 = data.observed + Vector3.UP * 0.12
			var marker := Color(1.0, 0.35, 0.35) if data.visible else Color(1.0, 0.85, 0.25)
			for axis: Vector3 in [Vector3.RIGHT, Vector3.FORWARD, Vector3.UP]:
				segments.append({"a": point - axis * 0.25, "b": point + axis * 0.25, "color": marker})
	if segments.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _material)
	for segment: Dictionary in segments:
		_mesh.surface_set_color(segment.color)
		_mesh.surface_add_vertex(to_local(segment.a))
		_mesh.surface_add_vertex(to_local(segment.b))
	_mesh.surface_end()
	segment_count = segments.size()


func _label(index: int) -> Label3D:
	while _labels.size() <= index:
		var label := Label3D.new()
		label.name = "BotDecision%d" % (_labels.size() + 1)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 24
		label.outline_size = 7
		label.pixel_size = 0.005
		label.no_depth_test = false
		add_child(label)
		_labels.append(label)
	return _labels[index]
