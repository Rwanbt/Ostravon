extends "res://labs/harvesting_lab/mining_lab.gd"

# World Lab runtime. It reuses the FP-1 mining lab verbatim for inventory,
# pickaxe strikes, fragment recovery and HUD wiring; only the deposit source
# changes: placements come from the versioned manifest instead of hardcoded
# positions. Decorative pines and stones stay plain scene nodes and are never
# registered as resources.

const ResourceNodeScript = preload("res://labs/harvesting_lab/resource_node.gd")
const MANIFEST_PATH := "res://labs/world_lab/placement_manifest.json"

var _metrics: Label
var _metrics_elapsed := 0.0
var _metrics_frames := 0
var _harvestable_total := 0


@onready var _world_metrics: Label = $Hud/Metrics


func _ready() -> void:
	super._ready()
	_metrics = _world_metrics
	if _ready_for_input:
		_status.text = "World Lab V0.1 — %d ressources récoltables (pierre, fer)." \
			% _harvestable_total


func _spawn_deposits() -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not parsed is Dictionary:
		return false
	var placements: Variant = (parsed as Dictionary).get("placements", [])
	if not placements is Array:
		return false
	for placement: Variant in placements:
		if not placement is Dictionary or not bool((placement as Dictionary)["harvestable"]):
			continue
		var node := ResourceNodeScript.new()
		node.name = str((placement as Dictionary)["id"])
		var resource_id := str((placement as Dictionary)["resource"])
		var asset := str((placement as Dictionary)["asset"])
		var capacity := int((placement as Dictionary)["capacity"])
		if node.configure(_catalog, resource_id, PICKAXE_ID, capacity, 0.0, asset) != OK:
			node.free()
			return false
		$Resources.add_child(node)
		var position: Array = (placement as Dictionary)["position"]
		node.position = Vector3(float(position[0]), float(position[1]), float(position[2]))
		node.rotation_degrees.y = float((placement as Dictionary)["rotation_y_deg"])
		node.scale = Vector3.ONE * float((placement as Dictionary)["scale"])
		node.strikes_per_cell = int((placement as Dictionary)["strikes"])
		_harvestable_total += 1
	return true


func _process(delta: float) -> void:
	if _metrics == null:
		return
	_metrics_elapsed += delta
	_metrics_frames += 1
	if _metrics_elapsed < 0.5:
		return
	var frames_per_second := float(_metrics_frames) / _metrics_elapsed
	var frame_ms := 1000.0 / maxf(frames_per_second, 0.001)
	var process_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var physics_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var memory_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var draw_calls := int(Performance.get_monitor(
		Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_metrics.text = "FPS %d | frame %.2f ms\nprocess %.2f ms | physics %.2f ms\nRAM %.0f MB | VRAM %.0f MB\ndraws %d" % [
		int(frames_per_second), frame_ms, process_ms, physics_ms, memory_mb, vram_mb,
		draw_calls]
	_metrics_elapsed = 0.0
	_metrics_frames = 0
