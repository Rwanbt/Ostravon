extends SceneTree
const Metrics = preload("res://tools/human/groom/scalp_sampling_metrics.gd")
func _initialize() -> void:
	var img := Image.create_empty(5,1,false,Image.FORMAT_RGBA8)
	img.set_pixel(0,0,Color.BLUE)
	img.set_pixel(1,0,Color.GREEN)
	img.set_pixel(2,0,Color(0,0.5,0.5))
	img.set_pixel(3,0,Color(0,0.25,0.75))
	img.set_pixel(4,0,Color.RED)
	var result: Dictionary = Metrics.measure(img,PackedInt32Array([0,4,8,12,16]))
	var ok: bool = result.valid==4 and result.invalid==1 and absf(result.display_green_share-0.4375)<0.002 and result.majority_fraction==0.2 and result.ratio_quartiles==[2,0,1,1]
	# Quantization of 0.25 can fall either side of its bin.
	ok = ok or (result.valid==4 and result.invalid==1 and absf(result.display_green_share-0.4375)<0.002 and result.majority_fraction==0.2 and result.ratio_quartiles==[1,1,1,1])
	ok = ok and Metrics.measure(img,PackedInt32Array([1])).is_empty() and Metrics.measure(img,PackedInt32Array([20])).is_empty() and Metrics.measure(img,PackedInt32Array()).is_empty() and Metrics.measure(img,PackedInt32Array([16])).is_empty()
	print("Hair sampling metrics: ",result," pass=",ok)
	print("%d passed, %d failed"%[int(ok),int(not ok)])
	quit(0 if ok else 1)
