extends RefCounted
## Procedural centerlines with regional sculpt offsets and geometric texture.
## Gravity is a static sag approximation, not a time-dependent simulation.
const Style = preload("res://systems/character/groom/data/human_hair_style.gd")
# Radius (m), pitch (m), planar-to-coil blend, axial shrink. Artistic defaults,
# not a measured physical taxonomy or a restriction on the player's style.
const PROFILES: Array[Vector4] = [
	Vector4(0,0.10,0,1), Vector4(0.006,0.085,0.0,0.95),
	Vector4(0.010,0.065,0.12,0.88), Vector4(0.014,0.055,0.25,0.79),
	Vector4(0.015,0.043,0.90,0.68), Vector4(0.010,0.030,1,0.59),
	Vector4(0.007,0.020,1,0.49), Vector4(0.005,0.014,1,0.39),
	Vector4(0.0038,0.010,0.75,0.30), Vector4(0.0026,0.007,0.55,0.23),
]

static func region_weights(p: Vector3) -> PackedFloat32Array:
	var front: float = smoothstep(0.065,0.135,p.z)
	var back: float = 1.0-smoothstep(-0.02,0.055,p.z)
	var sides: float = smoothstep(0.027,0.066,absf(p.x))*(1.0-front*0.7)*(1.0-back*0.5)
	var crown: float = maxf(0.08,1.0-front-back-sides*0.7)
	var front_side: float = smoothstep(0.006,0.047,absf(p.x))
	var result := PackedFloat32Array([front*(1.0-front_side*0.85),crown,back,sides if p.x<0 else 0.0,sides if p.x>=0 else 0.0,front*front_side if p.x<0 else 0.0,front*front_side if p.x>=0 else 0.0])
	var total: float = 0.0
	for w: float in result:
		total += w
	for i: int in result.size():
		result[i] /= total
	return result

static func sculpt_offsets(style: RefCounted,p: Vector3) -> Array[Vector3]:
	var weights: PackedFloat32Array = region_weights(p)
	var offsets: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
	for i: int in weights.size():
		for j: int in 2:
			var prefix: String = "hair_sculpt_"+Style.SCULPT_REGIONS[i]+("_mid_" if j==0 else "_tip_")
			offsets[j] += Vector3(style.values[prefix+"x"],style.values[prefix+"y"],style.values[prefix+"z"])*weights[i]
	return offsets

static func sculpt_at(offsets: Array[Vector3], t: float) -> Vector3:
	# Quadratic interpolation through root (0), mid (0.5), tip (1).
	return offsets[0]*4.0*t*(1.0-t)+offsets[1]*t*(2.0*t-1.0)

static func segment_count(style: RefCounted, name: String) -> int:
	var kind: int = int(style.values[name+"_type"])
	if kind == 0:
		return 12 if name=="hair" else 8
	var p: Vector4 = PROFILES[kind]
	var length: float = style.values[name+"_length"]
	if name=="hair":
		length *= maxf(1.0,maxf(style.values["hair_front_length"],maxf(style.values["hair_back_length"],style.values["hair_crown_length"])))
	var scale: float = style.values["hair_curl_scale"] if name=="hair" else 1.0
	return clampi(ceili(length*p.w/(p.y*scale)*9.0),16,48)

static func axial_scale(style: RefCounted,name: String) -> float:
	var profile: Vector4 = PROFILES[int(style.values[name+"_type"])]
	return lerpf(profile.w,1.0,clampf(style.values[name+"_weight"]*style.values[name+"_gravity"]*0.14*(1.0-style.values[name+"_stiffness"]),0.0,1.0))

static func texture(points: PackedVector3Array, length: float, normal: Vector3, tangent: Vector3, random: Vector3, style: RefCounted, name: String, p: Vector3) -> PackedVector3Array:
	var kind: int = int(style.values[name+"_type"])
	if kind==0 and (name!="hair" or style.values["hair_frizz"]<=0.0):
		return points
	var profile: Vector4 = PROFILES[kind]
	var scale: float = style.values["hair_curl_scale"] if name=="hair" else 1.0
	var clump: float = style.values["hair_clump"] if name=="hair" else 0.45
	var frizz: float = style.values["hair_frizz"] if name=="hair" else 0.1
	# Nearby follicles share some phase, making locks instead of independent noise.
	var coherent: float = sin(p.x*125.0+p.z*91.0+p.y*52.0)*PI
	var phase: float = lerpf(random.z*TAU,coherent,clump)
	var radius: float = minf(profile.x*scale,length*0.30)*lerpf(0.65,1.35,style.values[name+"_curl"])
	var stretch: float = axial_scale(style,name)
	radius *= clampf(1.0-(stretch-profile.w)*0.9,0.6,1.0)
	if kind==0:
		radius = minf(length*0.025,0.003)*frizz
	var cycles: float = maxf(0.2,length*stretch/(profile.y*scale))
	cycles = minf(cycles,float(points.size()-1)/6.0)
	var axis_a: Vector3 = normal.cross(tangent).normalized()
	if axis_a.length_squared()<0.01:
		axis_a = Vector3.RIGHT
	var axis_b: Vector3 = tangent.cross(axis_a).normalized()
	var result: PackedVector3Array = points.duplicate()
	for i: int in range(1,points.size()):
		var t: float = float(i)/float(points.size()-1)
		var direction: Vector3 = (points[mini(i+1,points.size()-1)]-points[i-1]).normalized()
		# Parallel transport avoids random frame flips around curved centerlines.
		var next_a: Vector3 = (axis_a-direction*axis_a.dot(direction)).normalized()
		if next_a.length_squared()>0.01:
			axis_a = next_a
		axis_b = direction.cross(axis_a).normalized()
		var theta: float = phase+TAU*cycles*t
		var wave: float = sin(theta)
		if kind>=8:
			wave = lerpf(wave,asin(clampf(wave,-1.0,1.0))*2.0/PI,0.75)
		var envelope: float = smoothstep(0.0,0.15,t)*lerpf(1.0,0.7,t)
		result[i] += (axis_a*wave+axis_b*cos(theta)*profile.z)*radius*envelope
		result[i] += axis_b*sin(theta*2.7+random.x*TAU)*radius*frizz*0.25*envelope
	return result

static func outside_head(point: Vector3,center: Vector3,radii: Vector3,face_front: float,face_bottom: float,face_top: float,front_drape: float) -> Vector3:
	# Coarse rest-space clearance, NOT a mesh collision or cloth solver.
	var q: Vector3 = (point-center)/radii
	if q.length_squared()<1.0 and q.length_squared()>0.00001:
		point = center+q.normalized()*radii
	if front_drape>0.01 and point.y>face_bottom and point.y<face_top and point.z>center.z and absf(point.x)<radii.x*0.95:
		var clearance: float = smoothstep(face_bottom,face_bottom+0.012,point.y)*(1.0-smoothstep(face_top-0.012,face_top,point.y))
		point.z = lerpf(point.z,maxf(point.z,face_front+0.006),clearance)
	return point


static func brush_influence(style: RefCounted, roots: PackedVector3Array, root_index: int) -> Vector4:
	# Compact rest-space strokes follow the same anatomical follicle through morphing.
	var result := Vector4.ZERO
	var zone: int = 0 if root_index<2200 else 1 if root_index<3200 else 2
	for stroke: Array in style.strokes:
		var anchor: int = int(stroke[0])
		var anchor_zone: int = 0 if anchor<2200 else 1 if anchor<3200 else 2
		if anchor_zone!=zone:
			continue
		var distance: float = roots[root_index].distance_to(roots[anchor])
		if distance>=stroke[1]:
			continue
		var influence: float = 1.0-smoothstep(0.0,float(stroke[1]),distance)
		result += Vector4(stroke[2],stroke[3],stroke[4],stroke[5])*influence
	return Vector4(clampf(result.x,-0.2,0.2),clampf(result.y,-0.2,0.2),clampf(result.z,-0.2,0.2),clampf(result.w,-0.15,0.15))
