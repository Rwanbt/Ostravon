extends RefCounted
## Generate crossed, tapered hair cards from stable anatomical roots.
## This is a static groom builder, not a hair physics solver.

const Roots = preload("res://systems/character/groom/legacy/hair_roots.gd")
const Guides = preload("res://systems/character/groom/legacy/human_groom_guides.gd")
const RIBBONS: int = 2
const ZONES: Array[String] = ["hair", "beard", "moustache"]


func build(zone: int, roots: RefCounted, deformed: Dictionary, style: RefCounted) -> Dictionary:
	var name: String = ZONES[zone]
	var density: float = style.values[name + "_density"]
	var segments: int = Guides.segment_count(style,name)
	if density <= 0.0:
		return {"mesh": null, "roots": 0, "triangles": 0}
	var positions: PackedVector3Array = deformed["positions"]
	var normals: PackedVector3Array = deformed["normals"]
	var vertices := PackedVector3Array()
	var vertex_normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var start: int = 0
	for preceding: int in zone:
		start += Roots.COUNTS[preceding]
	var count: int = 0
	var pick_ids := PackedInt32Array()
	var pick_points := PackedVector3Array()
	var guide_sums: Array[Vector3] = []
	var guide_counts: Array[int] = []
	for j: int in Guides.Style.SCULPT_REGIONS.size()*3:
		guide_sums.append(Vector3.ZERO)
		guide_counts.append(0)
	# Approximate a scalp ellipsoid from the actual deformed root positions.
	var bounds := AABB(positions[0], Vector3.ZERO)
	for i: int in Roots.COUNTS[0]:
		bounds = bounds.expand(positions[i])
	var center: Vector3 = bounds.get_center() - Vector3(0, bounds.size.y * 0.26, 0)
	var radii: Vector3 = Vector3(maxf(bounds.size.x * 0.5, 0.025),
		maxf(bounds.size.y * 0.76, 0.04), maxf(bounds.size.z * 0.5, 0.025))
	var face_front: float = bounds.end.z
	var face_bottom: float = positions[Roots.COUNTS[0]].y
	for i: int in range(Roots.COUNTS[0],positions.size()):
		face_front = maxf(face_front,positions[i].z)
		face_bottom = minf(face_bottom,positions[i].y)
	for i: int in range(start, start + Roots.COUNTS[zone]):
		var neutral: Vector3 = roots.base_positions[i]
		var random: Vector3 = roots.randoms[i]
		if not _include(zone, neutral, roots.margins[i], random.x, density, style):
			continue
		var normal: Vector3 = normals[i]
		var root: Vector3 = positions[i] + normal * 0.0007
		var length: float = style.values[name + "_length"] * lerpf(0.82, 1.17, random.y)
		var thickness: float = style.values[name + "_thickness"]
		var curl: float = style.values[name + "_curl"]
		var flow: Vector3
		var lift: float
		if zone == 0:
			var top: float = smoothstep(1.56, 1.64, neutral.y)
			length *= lerpf(style.values["side_length"], 1.0, top)
			var front_zone: float = smoothstep(0.055,0.135,neutral.z)
			var back_zone: float = 1.0-smoothstep(-0.02,0.055,neutral.z)
			length *= lerpf(1.0,style.values["hair_front_length"],front_zone)
			length *= lerpf(1.0,style.values["hair_back_length"],back_zone)
			length *= lerpf(1.0,style.values["hair_crown_length"],top*(1.0-front_zone))
			var fade: float = smoothstep(1.50+style.values["hair_fade_height"]*0.095,
				1.53+style.values["hair_fade_height"]*0.095,neutral.y)
			length *= lerpf(1.0,lerpf(0.045,1.0,fade),style.values["hair_fade"])
			length = clampf(length,0.001,0.32)
			var part_offset: float = neutral.x - style.values["hair_part"] * 0.042
			var side: float = tanh(part_offset * 70.0)
			var front: float = smoothstep(0.075, 0.14, neutral.z)
			flow = Vector3(side * 0.58 + style.values["hair_sweep"] * 0.8,
				-0.85 * (1.0 - top) + front * 0.65, -0.80 - front * 0.6)
			flow = flow.lerp(Vector3(0,0.2,-1),style.values["hair_back_sweep"])
			flow = flow.lerp(Vector3(style.values["hair_fringe_sweep"],-0.9,1.0),front_zone*style.values["hair_fringe"])
			lift = lerpf(0.04, 0.55, style.values["hair_volume"])
		elif zone == 1:
			var chin: float = 1.0-smoothstep(0.012,0.05,absf(neutral.x))
			length *= lerpf(style.values["beard_side_length"],style.values["beard_chin_length"],chin)
			length *= lerpf(1.0,lerpf(0.25,1.35,chin),style.values["beard_point"])
			length = clampf(length,0.001,0.25)
			flow = Vector3(neutral.x * 1.1, -1.0, 0.12)
			lift = 0.11
		else:
			var tip: float = smoothstep(0.009,0.034,absf(neutral.x))
			length *= lerpf(1.0,style.values["moustache_tip_length"],tip)
			length = minf(length,0.10)
			flow = Vector3(signf(neutral.x) * lerpf(0.15, 1.8, style.values["moustache_sweep"]),
				-0.70, 0.08)
			lift = 0.12
		var tangent: Vector3 = (flow - normal * flow.dot(normal)).normalized()
		if tangent.length_squared() < 0.01:
			tangent = normal.cross(Vector3.RIGHT).normalized()
		if tangent.length_squared() < 0.01:
			tangent = normal.cross(Vector3.UP).normalized()
		var lateral: Vector3 = tangent.cross(normal).normalized()
		var points := PackedVector3Array()
		var brush: Vector4 = Guides.brush_influence(style,roots.base_positions,i)
		length = clampf(length+brush.w,0.001,0.32 if zone==0 else 0.25 if zone==1 else 0.14)
		var fiber_length: float = length
		length *= Guides.axial_scale(style,name)
		var sag: float = style.values[name+"_gravity"]*style.values[name+"_weight"]*(1.0-style.values[name+"_stiffness"])
		var offsets: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
		if zone==0:
			offsets = Guides.sculpt_offsets(style,neutral)
		var drape: float = style.values["hair_face_drape"]*smoothstep(0.04,0.12,neutral.z) if zone==0 else 0.0
		if zone==0:
			var distance_to_part: float = absf(neutral.x-style.values["hair_part"]*0.042)
			drape *= lerpf(1.0,smoothstep(0.005,0.045,distance_to_part),style.values["hair_drape_split"])
		var radial: Vector3 = ((root-center)/radii).normalized()
		var angular_flow: Vector3 = (flow-radial*flow.dot(radial)).normalized()
		if angular_flow.length_squared() < 0.01:
			angular_flow = (tangent/radii).normalized()
			angular_flow = (angular_flow-radial*angular_flow.dot(radial)).normalized()
		var arc_length: float = minf(length, 0.09)
		var angular_distance: float = arc_length / maxf((angular_flow*radii).length(),0.04)
		for segment: int in range(segments + 1):
			var t: float = float(segment) / segments
			var wave: float = sin(t * TAU * lerpf(0.65, 2.0, curl) + random.z * TAU) - sin(random.z * TAU)
			var bend: float = curl * 0.11 * length * wave * t
			var point: Vector3
			if zone == 0:
				var arc_t: float = minf(length*t/maxf(arc_length,0.001),1.0)
				var angle: float = angular_distance*arc_t
				var guide: Vector3 = radial*cos(angle)+angular_flow*sin(angle)
				var outward: Vector3 = (guide/radii).normalized()
				point = root + (guide-radial)*radii
				point += outward * minf(length,0.09) * lift * sin(arc_t*PI*0.75)
				var tail: float = maxf(length*t-arc_length,0.0)
				if tail > 0.0:
					var down: Vector3 = (Vector3.DOWN + outward*0.25 + Vector3(0,0,-0.25)).normalized()
					point += down*tail*lerpf(0.35,1.45,clampf(sag,0.0,1.5)/1.5)
				point += lateral * bend
				# A front guide can leave the scalp and hang in front of the face.
				var forward_drop: Vector3 = root + Vector3(0,0,1)*minf(length*0.25,0.032)*sin(t*PI*0.5) + Vector3.DOWN*length*t*lerpf(0.25,1.0,clampf(sag,0.0,1.0))
				forward_drop.x += length*t*t*(style.values["hair_drape_sweep"]*0.65+signf(neutral.x-style.values["hair_part"]*0.042)*style.values["hair_drape_split"]*0.40)
				point = point.lerp(forward_drop,drape*smoothstep(0.0,0.22,t))
				# Tight natural coils lift away from the head unless held or stretched.
				var coil_lift: float = smoothstep(5.0,9.0,style.values["hair_type"])*(1.0-style.values["hair_stiffness"]*0.6)*(1.0-clampf(sag*0.25,0.0,0.8))
				point = point.lerp(root+normal*length*t+tangent*length*t*0.20,coil_lift*(1.0-drape))
				point += Vector3.DOWN*minf(length*0.22,0.055)*sag*t*t
				point = point.lerp(root + normal*length*t + tangent*length*t*0.20,
					style.values["hair_spike"])
				# Very short hair follows the follicle rather than forming flat patches.
				point = point.lerp(root + normal*length*t*0.65 + tangent*length*t*0.65,
					1.0-smoothstep(0.004,0.015,length))
			else:
				if zone == 1:
					# Avoid projecting downward onto the underside of the chin:
					# that projection could reverse direction and splay long hairs.
					var down: Vector3 = (Vector3.DOWN+Vector3(normal.x*0.16,0,0.18)).normalized()
					var guide_flow: Vector3 = tangent.lerp(down,smoothstep(0.008,0.045,length)).normalized()
					point = root + normal*length*lift*(1.0-exp(-t*5.0)) + guide_flow*length*t*(1.0-curl*0.25)+lateral*bend
					var convergence: float = style.values["beard_point"]*t*t*0.62
					point.x = lerpf(point.x,root.x*0.25,convergence)
					point = point.lerp(root+normal*length*t*0.75+tangent*length*t*0.5,1.0-smoothstep(0.003,0.012,length))
				else:
					point = root + normal*length*lift*(1.0-exp(-t*5.0))+tangent*length*t*(1.0-curl*0.25)+lateral*bend
					point += Vector3.UP*style.values["moustache_tip_lift"]*length*t*t*smoothstep(0.008,0.03,absf(neutral.x))
			if zone==0:
				point += Guides.sculpt_at(offsets,t)
			elif t>0.0:
				point += Vector3.DOWN*length*0.12*sag*t*t
			point += Vector3(brush.x,brush.y,brush.z)*t*t
			points.append(point)
		points = Guides.texture(points,fiber_length,normal,tangent,random,style,name,neutral)
		if zone==0:
			for j: int in range(1,points.size()):
				if drape>0.01 or offsets[0].length_squared()+offsets[1].length_squared()+Vector3(brush.x,brush.y,brush.z).length_squared()>0.000001:
					points[j] = Guides.outside_head(points[j],center,radii,face_front,face_bottom,bounds.end.y-0.045,maxf(drape,smoothstep(0.0,0.025,maxf(maxf(offsets[0].z,offsets[1].z),brush.z))))
			var weights: PackedFloat32Array = Guides.region_weights(neutral)
			for region: int in weights.size():
				if weights[region]<0.32:
					continue
				for j: int in 3:
					guide_sums[region*3+j] += points[0 if j==0 else floori(segments*0.5) if j==1 else segments]
					guide_counts[region*3+j] += 1
		pick_ids.append(i)
		for j: int in [0,floori(segments*0.5),segments]:
			pick_points.append(points[j])
		var width: float = (0.0105 if zone == 0 else 0.0035 if zone == 1 else 0.0028) * thickness
		width *= clampf(sqrt(length / (0.035 if zone == 0 else 0.02)), 0.4, 1.55)
		width *= lerpf(0.83, 1.2, random.z)
		width = minf(width, maxf(0.00055, fiber_length*0.38))
		if int(style.values[name+"_type"])>0:
			width = minf(width,Guides.PROFILES[int(style.values[name+"_type"])].x*lerpf(1.25,1.8,smoothstep(5.0,9.0,style.values[name+"_type"])))
		for ribbon: int in RIBBONS:
			var first: int = vertices.size()
			for segment: int in range(segments + 1):
				var t: float = float(segment) / segments
				var direction: Vector3 = (points[mini(segment+1, segments)] -
					points[maxi(segment-1, 0)]).normalized()
				if direction.length_squared() < 0.01:
					direction = tangent
				var side: Vector3 = direction.cross(normal).normalized()
				if side.length_squared() < 0.01:
					side = lateral
				if ribbon == 1:
					side = direction.cross(side).normalized()
				var shading_normal: Vector3 = side.cross(direction).normalized()
				# Bias lighting toward the outer groom, not individual flat cards.
				var surface_mix: float = lerpf(0.15,0.48,smoothstep(1.0,6.0,style.values[name+"_type"]))
				shading_normal = (shading_normal * surface_mix + normal * (1.0-surface_mix)).normalized()
				var half_width: float = width * 0.5 * lerpf(1.0, 0.08, pow(t, 1.8))
				for edge: int in 2:
					vertices.append(points[segment] + side * half_width * (-1.0 if edge == 0 else 1.0))
					vertex_normals.append(shading_normal)
					tangents.append_array(PackedFloat32Array([side.x,side.y,side.z,1.0]))
					uvs.append(Vector2(float(edge), t))
					colors.append(Color(random.z, random.y, 0.0, 1.0))
				if segment < segments:
					var a: int = first + segment * 2
					indices.append_array(PackedInt32Array([a,a+2,a+1,a+1,a+2,a+3]))
		count += 1
	if count == 0:
		return {"mesh": null, "roots": 0, "triangles": 0}
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = vertex_normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var handles: Array[Vector3] = []
	for j: int in guide_sums.size():
		handles.append(guide_sums[j]/guide_counts[j] if guide_counts[j]>0 else Vector3.INF)
	return {"mesh": mesh, "roots": count, "triangles": indices.size() / 3, "segments":segments,"handles":handles,"pick_ids":pick_ids,"pick_points":pick_points}


func _include(zone: int, p: Vector3, margin: float, random: float, density: float, style: RefCounted) -> bool:
	if zone == 0:
		var temple: float = smoothstep(0.027, 0.066, absf(p.x)) * smoothstep(0.075, 0.14, p.z)
		var line: float = lerpf(-0.013, 0.031, style.values["hairline"]) + temple * style.values["temple_recession"] * 0.038
		var strip: float = 1.0-smoothstep(style.values["hair_strip_width"]*0.065,
			style.values["hair_strip_width"]*0.065+0.006,absf(p.x))
		return margin >= line and random < density*lerpf(1.0,strip,style.values["hair_strip"])
	if zone == 1:
		var cheek: float = smoothstep(0.015, 0.05, absf(p.x))
		var sideburn: float = smoothstep(1.498, 1.54, p.y) * cheek
		var coverage: float = lerpf(style.values["beard_chin"], style.values["beard_cheek"], cheek)
		coverage = lerpf(coverage, style.values["beard_sideburn"], sideburn)
		var upper: float = lerpf(1.475,1.545,style.values["beard_cheek_line"])
		var lower: float = lerpf(1.425,1.481,style.values["beard_neck_line"])
		if p.y < lower or p.y > upper + sideburn*0.025:
			return false
		if absf(p.x)>style.values["beard_width"]*0.073:
			return false
		var goatee: float = (1.0-smoothstep(0.014,0.033,absf(p.x)))*(1.0-smoothstep(1.48,1.50,p.y))
		coverage = lerpf(coverage,goatee,style.values["beard_goatee"])
		var patch: float = (1.0-smoothstep(0.006,0.018,absf(p.x)))*smoothstep(1.455,1.473,p.y)
		coverage = lerpf(coverage,patch,style.values["beard_soul_patch"])
		return random < density * coverage
	if absf(p.x)>style.values["moustache_width"]*0.036:
		return false
	if absf(p.x)<style.values["moustache_center_gap"]*0.014:
		return false
	return random < density
