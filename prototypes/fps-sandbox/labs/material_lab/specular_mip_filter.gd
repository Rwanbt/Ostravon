extends RefCounted
## Editor-only roughness prefilter. Same RGB8 ORM footprint and shader reads.
## Approximate unresolved normal variance, not measured surface roughness.
const STRENGTH := 0.5
const MAX_INCREASE := 0.15
const QUANTIZATION_MARGIN := 0.008
const MAX_SIZE := 2048

static func build(orm: Image, normal: Image) -> Image:
	if orm == null or normal == null or orm.get_size() != normal.get_size():
		return null
	var size := orm.get_width()
	if size < 2 or size > MAX_SIZE or orm.get_height() != size or (size & (size-1)) != 0:
		return null
	if orm.get_format() != Image.FORMAT_RGB8 or normal.get_format() != Image.FORMAT_RGB8:
		return null
	var o := orm.duplicate() as Image
	var n := normal.duplicate() as Image
	o.clear_mipmaps()
	n.clear_mipmaps()
	# Average encoded vectors WITHOUT renormalizing: their mean length
	# retains unresolved directional spread. No sRGB conversion.
	if o.generate_mipmaps(false) != OK or n.generate_mipmaps(false) != OK:
		return null
	var data := o.get_data()
	var normals := n.get_data()
	for level in range(1,o.get_mipmap_count()+1):
		var offset := o.get_mipmap_offset(level)
		var count := maxi(1,size >> level)
		for p in count*count:
			var i := offset+p*3
			var x := normals[i]/127.5-1.0
			var y := normals[i+1]/127.5-1.0
			var z := normals[i+2]/127.5-1.0
			var spread := maxf(0.0,1.0-sqrt(x*x+y*y+z*z)-QUANTIZATION_MARGIN)
			if spread <= 0.0:
				continue
			var r := data[i+1]/255.0
			# GGX perceptual roughness: alpha=r². Add a bounded variance
			# proxy to alpha², then convert back. Never reduce roughness.
			var filtered := minf(1.0,minf(r+MAX_INCREASE,pow(r*r*r*r+STRENGTH*spread,0.25)))
			data[i+1] = maxi(data[i+1],roundi(filtered*255.0))
	return Image.create_from_data(size,size,true,Image.FORMAT_RGB8,data)
