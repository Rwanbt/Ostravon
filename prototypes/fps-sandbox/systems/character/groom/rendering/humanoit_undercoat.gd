extends RefCounted
## Humanoit b802c2a, src/hair-studio/curves.js:spreadUndercoat (follow=true)
## and src/portrait/surface.js:random. MIT notice in humanoit_root_pigment.gdshaderinc.
## Adaptations: variable knot count, body-local rest transform and HM08 head center.
const CENTER := Vector3(0.0,1.56,0.055)
const RADII := Vector3(0.09,0.121,0.109)
const SEED := 709

static func apply(strands: Dictionary, head: Transform3D) -> Dictionary:
	var output := strands.duplicate()
	var curves: Dictionary = strands.curves.duplicate()
	output.curves = curves
	var state := SEED
	var ids: Array = curves.keys()
	ids.sort()
	var inverse := head.affine_inverse()
	var count := 0
	for id: int in ids:
		state = _next(state)
		if state/4294967296.0>0.55:
			continue
		state = _next(state)
		if strands.pin_fractions.has(id):
			continue
		var offset := (state/4294967296.0-0.5)*0.068
		var original: PackedVector3Array = curves[id]
		var moved := spread(inverse*original,offset)
		if moved.is_empty():
			continue
		var result := original.duplicate()
		for j in range(1,result.size()-1):
			result[j] = head*moved[j]
		curves[id] = result
		count += 1
	output.undercoat_count = count
	return output

static func _next(state: int) -> int:
	return (state*1664525+1013904223)&0xffffffff

static func spread(points: PackedVector3Array, offset: float, center: Vector3 = CENTER) -> PackedVector3Array:
	var last := points.size()-1
	var shift := PackedVector3Array()
	shift.resize(points.size())
	var lateral := Vector3.ZERO
	var arc := 0.0
	var peak := 0.0
	for j in range(1,last):
		var radial := points[j]-center
		var height := radial.y
		radial.y = maxf(height,0.0)
		var tangent := points[mini(j+3,last)]-points[maxi(j-3,0)]
		var axis := radial.cross(tangent)
		lateral = lateral*0.58+axis*(0.42/maxf(0.0004,axis.length()))
		arc += points[j].distance_to(points[j-1])
		var reach := points[j].distance_to(points[0])
		var taper := 1.0-smoothstep(0.70,1.0,float(j)/last)
		var radius := (radial/RADII).length()
		var scalp := smoothstep(-0.115,-0.052,height)*(1.0-smoothstep(1.22,1.95,radius))
		var weight := smoothstep(0.0,0.045,(arc+reach)*0.5)*taper
		weight *= (1.0-0.55*smoothstep(0.064,0.104,radial.z))*(0.16+0.84*scalp)
		var pull := 0.36*weight*scalp*clampf(1.0-1.025/maxf(radius,0.000001),0.0,0.15)
		shift[j] = lateral*offset*weight-radial*pull
		peak = maxf(peak,weight)
	if peak<0.06:
		return PackedVector3Array()
	for j in range(1,last):
		shift[j] = shift[j]*0.68+shift[j-1]*0.32
	for j in range(last-1,0,-1):
		shift[j] = shift[j]*0.68+shift[j+1]*0.32
	var result := points.duplicate()
	for j in range(1,last):
		result[j] += shift[j]
	return result
