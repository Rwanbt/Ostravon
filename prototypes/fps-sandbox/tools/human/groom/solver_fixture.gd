extends RefCounted
## Identical synthetic rest curves for CPU and TressFX qualification.
const STRANDS: int = 64
const POINTS: int = 16
const LENGTH: float = 0.24
const SPACING: float = 0.005
const DT: float = 1.0 / 60.0

static func curves(length: float = LENGTH) -> Array[PackedVector3Array]:
	var result: Array[PackedVector3Array] = []
	for strand: int in STRANDS:
		var origin := Vector3((float(strand%8)-3.5)*SPACING,0.3,(float(floori(strand/8.0))-3.5)*SPACING)
		var points := PackedVector3Array()
		for index: int in POINTS:
			points.append(origin+Vector3.RIGHT*length*float(index)/(POINTS-1))
		result.append(points)
	return result

static func write_tfx(path: String, data: Array[PackedVector3Array]) -> bool:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		return false
	file.store_float(4.0)
	for field: int in [data.size(),POINTS,160,0]:
		file.store_32(field)
	for index: int in 35:
		file.store_32(0)
	for points: PackedVector3Array in data:
		for index: int in points.size():
			var point: Vector3 = points[index]
			for value: float in [point.x,point.y,point.z,0.0 if index<2 else 1.0]:
				file.store_float(value)
	return file.get_error()==OK

static func metrics(rest: Array[PackedVector3Array], current: Array[PackedVector3Array], offset: Vector3 = Vector3.ZERO) -> Dictionary:
	if current.size()!=rest.size():
		return {"valid":false}
	var maximum: float = 0.0
	var squares: float = 0.0
	var count: int = 0
	var root_error: float = 0.0
	var tip_drop: float = 0.0
	var max_angle: float = 0.0
	for strand: int in rest.size():
		var a: PackedVector3Array=rest[strand]
		var b: PackedVector3Array=current[strand]
		if b.size()!=a.size():
			return {"valid":false}
		for point: Vector3 in b:
			if not point.is_finite():
				return {"valid":false}
		for index: int in [0,1]:
			root_error=maxf(root_error,b[index].distance_to(a[index]+offset))
		tip_drop+=a[-1].y+offset.y-b[-1].y
		for index: int in range(1,a.size()):
			var expected: float=a[index].distance_to(a[index-1])
			var error: float=absf(b[index].distance_to(b[index-1])/expected-1.0)
			maximum=maxf(maximum,error)
			squares+=error*error
			count+=1
			if index>1:
				max_angle=maxf(max_angle,rad_to_deg((b[index-1]-b[index-2]).angle_to(b[index]-b[index-1])))
	return {"valid":true,"max_segment_error_pct":maximum*100.0,"rms_segment_error_pct":sqrt(squares/count)*100.0,"root_error_mm":root_error*1000,"mean_tip_drop_m":tip_drop/rest.size(),"max_turn_deg":max_angle}
