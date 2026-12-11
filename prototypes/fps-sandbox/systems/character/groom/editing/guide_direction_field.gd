extends RefCounted
## Compact local directional field in one BODY coordinate system.
## Part width controls the full transition band, not root density.
const MAX_ROOTS: int = 768
const EPS: float = 0.000001

static func directions(positions: PackedVector3Array, normals: PackedVector3Array, center: Vector3, axis: Vector3, radius_m: float, mode: int, strength: float, clockwise: bool = true, part_width_m: float = 0.005) -> Dictionary:
	if positions.is_empty() or positions.size()>MAX_ROOTS or positions.size()!=normals.size() or not center.is_finite() or not axis.is_finite():
		return {}
	if not is_finite(radius_m) or radius_m<0.010 or radius_m>0.100 or not is_finite(strength) or strength<0.0 or strength>1.0 or mode<0 or mode>2:
		return {}
	if not is_finite(part_width_m) or part_width_m<0.001 or part_width_m>0.020:
		return {}
	var nearest: int = -1
	var nearest_distance: float = INF
	for id: int in positions.size():
		if not positions[id].is_finite() or not normals[id].is_finite() or not normals[id].is_normalized():
			return {}
		var d: float = positions[id].distance_to(center)
		if d<nearest_distance:
			nearest_distance = d
			nearest = id
	if nearest_distance>0.012 or strength==0.0:
		return {}
	var n: Vector3 = normals[nearest]
	var tangent: Vector3 = axis-n*axis.dot(n)
	# Finite components alone do not guarantee a finite projection or norm.
	var tangent_length: float = tangent.length()
	if not is_finite(tangent_length) or tangent_length<EPS:
		return {}
	tangent /= tangent_length
	var across: Vector3 = n.cross(tangent).normalized()
	var result: Dictionary = {}
	for id: int in positions.size():
		var delta: Vector3 = positions[id]-center
		var distance: float = delta.length()
		var normal: Vector3 = normals[id]
		var agreement: float = n.dot(normal)
		if distance>=radius_m or agreement<=0.2:
			continue
		var weight: float = strength*(1.0-smoothstep(0.0,radius_m,distance))*smoothstep(0.2,0.65,agreement)
		var desired: Vector3 = tangent
		if mode==1:
			var side: float = delta.dot(across)
			weight *= smoothstep(0.0,part_width_m*0.5,absf(side))
			desired = across*signf(side)
		elif mode==2:
			var radial: Vector3 = delta-n*delta.dot(n)
			var radial_distance: float = radial.length()
			if radial_distance<EPS:
				continue
			radial /= radial_distance
			weight *= smoothstep(0.0,0.008,radial_distance)
			# Looking toward the scalp along -normal, negative rotation is clockwise.
			desired = radial*0.35+n.cross(radial)*( -1.0 if clockwise else 1.0)
		# Transport from the reference tangent plane to the local plane;
		# minimal rotation preserves handedness on curved surfaces.
		var local: Vector3 = Quaternion(n,normal)*desired
		local -= normal*local.dot(normal)
		var local_length: float = local.length()
		if not is_finite(weight) or weight<=0.0 or not is_finite(local_length) or local_length<EPS:
			continue
		result[id] = {"direction":local/local_length,"weight":weight}
	return result
