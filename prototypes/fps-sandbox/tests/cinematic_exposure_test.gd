extends SceneTree
const Exposure = preload("res://systems/lighting/cinematic_exposure.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	var exposure := Exposure.new()
	check(not exposure.apply(camera, false), "Mobile fallback leaves camera unchanged")
	check(not exposure.apply(null, true), "Null camera rejected")
	check(exposure.apply(camera, true), "Enable native metering")
	check(exposure.active(), "Active ownership")
	var owned := camera.attributes as CameraAttributesPractical
	check(owned.auto_exposure_enabled, "Meter enabled")
	check(exposure.mode == Exposure.Mode.COMFORT, "Comfort default")
	check(is_equal_approx(log(owned.auto_exposure_max_sensitivity / owned.auto_exposure_min_sensitivity) / log(2.0), 0.70), "Comfort span 0.70 EV")
	check(not owned.dof_blur_near_enabled and not owned.dof_blur_far_enabled, "No added blur")
	check(not exposure.apply(camera, true), "Reentry rejected")
	check(exposure.select(Exposure.Mode.WIDE) and camera.attributes == owned, "Switch preserves active resource")
	check(exposure.mode == Exposure.Mode.WIDE and owned.auto_exposure_enabled, "Switch preserves native meter")
	check(not exposure.select(99) and exposure.mode == Exposure.Mode.WIDE, "Invalid switch is atomic")
	check(exposure.select(Exposure.Mode.COMFORT) and camera.attributes == owned, "Return to comfort without recreation")
	exposure.restore()
	check(camera.attributes == null and not exposure.active(), "Null original restored")
	check(exposure.mode == Exposure.Mode.FIXED, "Fixed mode restored")
	check(not exposure.apply(camera, true, 99), "Invalid mode rejected")
	check(exposure.apply(camera, true, Exposure.Mode.WIDE), "Wide reference available")
	check(is_equal_approx(camera.attributes.auto_exposure_max_sensitivity / camera.attributes.auto_exposure_min_sensitivity, 4.0), "Wide span 2 EV")
	exposure.restore()
	var reference := CameraAttributesPractical.new()
	reference.exposure_multiplier = 1.2
	camera.attributes = reference
	check(exposure.apply(camera, true), "Existing practical camera supported")
	check(camera.attributes != reference and not reference.auto_exposure_enabled, "Shared resource unchanged")
	check(is_equal_approx(camera.attributes.exposure_multiplier, 1.2), "Manual exposure preserved")
	exposure.restore()
	check(camera.attributes == reference, "Resource identity restored")
	camera.attributes = CameraAttributesPhysical.new()
	check(not exposure.apply(camera, true), "Physical camera rejected")
	camera.attributes = null
	check(exposure.apply(camera, true), "Repeat activation")
	camera.attributes = reference
	exposure.restore()
	check(camera.attributes == reference, "External replacement preserved")
	camera.free()
	print("CINEMATIC EXPOSURE "," ",checks-failures," passed, ",failures," failed")
	quit(0 if failures == 0 else 1)
