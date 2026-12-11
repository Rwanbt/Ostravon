extends SceneTree
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
var checks: int = 0
var failures: int = 0
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
func _initialize() -> void:
	var image := Image.create_empty(4,2,false,Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	image.set_pixel(0,0,Color.BLUE)
	image.set_pixel(1,0,Color.BLUE)
	image.set_pixel(2,0,Color.RED)
	image.set_pixel(3,0,Color.RED)
	image.set_pixel(0,1,Color("#202b35"))
	image.set_pixel(1,1,Color(0.5,0.5,0.5))
	var mask: Dictionary = Coverage.mask_pixels(image)
	expect(mask.scalp.size()==2 and mask.face.size()==2,"Mask rejects background and ambiguous colors")
	var zero: Dictionary = Coverage.measure(image,mask)
	expect(zero.scalp_coverage==0.0 and zero.face_coverage==0.0,"Hairless zero")
	var modified: Image = image.duplicate()
	modified.set_pixel(0,0,Color.GREEN)
	modified.set_pixel(2,0,Color.GREEN)
	modified.set_pixel(0,1,Color.GREEN)
	expect(Coverage.measure(modified,mask).scalp_coverage==0.5,"Scalp half")
	expect(Coverage.measure(modified,mask).face_coverage==0.5,"Face half; green outside mask ignored")
	modified.set_pixel(1,0,Color.GREEN)
	expect(Coverage.measure(modified,mask).scalp_coverage==1.0,"Full scalp")
	expect(Coverage.measure(Image.create_empty(2,2,false,Image.FORMAT_RGBA8),mask).is_empty(),"Reject different dimensions")
	expect(Coverage.measure(image,{}).is_empty(),"Reject missing mask")
	expect(Coverage.mask_pixels(null).is_empty(),"Reject absent image")
	print("Human groom coverage probe: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
