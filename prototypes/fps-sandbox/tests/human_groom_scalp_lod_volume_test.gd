extends SceneTree

const Density = preload("res://systems/character/groom/rendering/scalp_optical_density.gd")
const Preview = preload("res://systems/character/groom/rendering/scalp_lod_volume_preview.gd")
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

func _run() -> void:
	var curves: Dictionary = {0:PackedVector3Array([Vector3(0.1,1.65,-0.05),Vector3(0.1,1.75,-0.05)])}
	var volume: Dictionary = Density.bake(curves,{},0.00004,1.0,{"resolution":8})
	if expect(not volume.is_empty() and volume.texture!=null,"Real source density texture"):
		_verify_build(volume)
		_verify_rejections(volume)
	print("LOD volume CPU checks=",checks," failures=",failures)
	print("%d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify_build(volume: Dictionary) -> void:
	var result: Dictionary = Preview.build(volume,Color(0.24,0.12,0.06),0.5)
	if not expect(not result.is_empty(),"Build existing source density"):
		return
	var node: MeshInstance3D = result.node
	var box: BoxMesh = node.mesh
	expect(node.position.is_equal_approx(volume.bounds_min+volume.bounds_size*0.5),"Box centered in body-local bounds")
	expect(box.size.is_equal_approx(volume.bounds_size),"Box matches physical volume extent")
	expect(node.material_override==result.material and node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Independent material and no proxy shadows")
	expect(node.visible and result.metrics.max_steps==32 and result.metrics.missing_fraction==0.5,"Default budget and initial fraction")
	expect(Preview.set_fraction(result,0.0) and not node.visible,"Zero skips rasterization")
	expect(Preview.set_fraction(result,0.75) and node.visible and result.metrics.missing_fraction==0.75,"Reactivation without rebuild")
	expect(not Preview.set_fraction(result,NAN) and result.metrics.missing_fraction==0.75,"Nonfinite update preserves state")
	expect(not Preview.set_fraction(result,-0.1) and not Preview.set_fraction(result,1.1),"Reject invalid fraction update")
	expect(volume.texture!=null and volume.resolution==Vector3i(8,8,8),"Source volume retained")
	node.free()
	var disabled: Dictionary = Preview.build(volume,Color.BLACK,0.0,8)
	if expect(not disabled.is_empty(),"Minimum step budget"):
		expect(not disabled.node.visible and disabled.metrics.max_steps==8,"Disabled construction")
		disabled.node.free()

func _verify_rejections(volume: Dictionary) -> void:
	expect(Preview.build({},Color.WHITE,0.5).is_empty(),"Reject absent metadata")
	expect(Preview.build(volume,Color.WHITE,1.1).is_empty(),"Reject fraction above one")
	expect(Preview.build(volume,Color.WHITE,0.5,33).is_empty(),"Reject unbounded steps")
	expect(Preview.build(volume,Color.WHITE,0.5,7).is_empty(),"Reject steps below supported range")
	expect(Preview.build(volume,Color(NAN,0,0),0.5).is_empty(),"Reject nonfinite pigment")
	var invalid: Dictionary = volume.duplicate()
	invalid.bounds_size = Vector3.ZERO
	expect(Preview.build(invalid,Color.WHITE,0.5).is_empty(),"Reject degenerate bounds")
	invalid = volume.duplicate()
	invalid.cell_size_m *= 2.0
	expect(Preview.build(invalid,Color.WHITE,0.5).is_empty(),"Reject inconsistent cell metric")
	invalid = volume.duplicate()
	invalid.resolution = Vector3i(16,16,16)
	expect(Preview.build(invalid,Color.WHITE,0.5).is_empty(),"Reject mismatched texture dimensions")
	expect(not Preview.set_fraction({"node":1},0.5),"Reject malformed update handle")
