extends RefCounted
## Continuous display-space diagnostic, not optical transmittance.
## Green denotes visible fibre geometry, blue the bare scalp.
## No assumption that the final display transform is linear.
static func measure(image: Image, indices: PackedInt32Array) -> Dictionary:
	if image==null or image.is_empty() or indices.is_empty():
		return {}
	var copy: Image = image.duplicate()
	copy.convert(Image.FORMAT_RGBA8)
	var pixels: PackedByteArray = copy.get_data()
	var green_sum: float = 0.0
	var majority: int = 0
	var quarters: Array[int] = [0,0,0,0]
	var invalid: int = 0
	for index: int in indices:
		if index<0 or index%4!=0 or index+2>=pixels.size():
			return {}
		var g: float = pixels[index+1]
		var b: float = pixels[index+2]
		if g+b<1.0 or pixels[index]>maxf(g,b):
			invalid += 1
			continue
		var value: float = g/(g+b)
		green_sum += value
		if g>100 and g>pixels[index]+30 and g>b+30:
			majority += 1
		quarters[mini(3,floori(value*4.0))] += 1
	var valid: int = indices.size()-invalid
	if valid==0:
		return {}
	return {"pixels":indices.size(),"valid":valid,"invalid":invalid,"display_green_share":green_sum/valid,
		"majority_fraction":float(majority)/indices.size(),"ratio_quartiles":quarters}
