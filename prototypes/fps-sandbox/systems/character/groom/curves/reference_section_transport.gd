extends RefCounted
## Experimental authoring-only redistribution in measured horizontal sections.
## Preserve root, first edge, front/back families, and the original envelope.
const Guard = preload("res://systems/character/groom/curves/reference_sheet_transport.gd")
const EAR_HEIGHT: float = 0.0225
const BANK_DEPTH: float = 0.180
const MAX_SHIFT: float = 0.010
const MIN_GROUP: int = 12

static func section(line: PackedVector3Array,y: float) -> Vector3:
	for i: int in range(1,line.size()):
		var a: Vector3 = line[i-1]
		var b: Vector3 = line[i]
		if a.y>=y and b.y<y:
			return a.lerp(b,(a.y-y)/(a.y-b.y))
	return Vector3(NAN,NAN,NAN)

## Monotone rank transport. Endpoints remain fixed; no extra width is invented.
## The 5/95 percentile interval excludes isolated flyaways from the target.
static func rank_offsets(rows: Array) -> Dictionary:
	if rows.size()<MIN_GROUP:
		return {}
	rows = rows.duplicate()
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		return a.u<b.u if a.u!=b.u else a.id<b.id)
	var lo: int = floori((rows.size()-1)*0.05)
	var hi: int = ceili((rows.size()-1)*0.95)
	var left: float = rows[lo].u
	var right: float = rows[hi].u
	if right-left<0.004:
		return {}
	var out: Dictionary = {}
	for i: int in range(lo+1,hi):
		var row: Dictionary = rows[i]
		var target: float = lerpf(left,right,float(i-lo)/float(hi-lo))
		var delta: float = clampf(target-row.u,-MAX_SHIFT,MAX_SHIFT)
		if absf(delta)>0.00005:
			out[row.id]=delta
	return out

static func _groups(curves: Dictionary,bounds: AABB,surface: RefCounted) -> Array:
	var groups: Array = [[],[],[],[]]
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	for id: int in curves:
		var line: PackedVector3Array = curves[id]
		var ear: Vector3 = section(line,bounds.position.y+EAR_HEIGHT)
		if ear.is_finite() and absf(ear.x-center.x)>=half.x*0.78 and absf(ear.z-center.z+half.z*0.12)<=half.z*0.38:
			# Never borrow the anterior face framing or opposite side.
			groups[int(ear.x>=center.x)].append({"id":id,"u":ear.z})
		var bank: Vector3 = section(line,bounds.position.y-BANK_DEPTH)
		if bank.is_finite() and bank.z>center.z and absf(bank.x-center.x)>half.x*0.25:
			var hit: Dictionary = surface.segment_contact(Vector3(bank.x,bank.y,center.z+0.60),Vector3(bank.x,bank.y,center.z-0.60))
			if not hit.is_empty() and bank.z>=hit.point.z:
				groups[2+int(bank.x>=center.x)].append({"id":id,"u":absf(bank.x-center.x)})
	return groups

## Protect the frontmost profile layer at several shoulder heights.
## A transverse change in x also changes perspective projection from the
## side; keep those silhouette-defining daughter fibres exactly in place.
static func _profile_protected(rows: Array,curves: Dictionary,bounds: AABB) -> Dictionary:
	var protected: Dictionary = {}
	for depth: float in [0.060,0.100,0.140,0.180]:
		var sections: Array = []
		for row: Dictionary in rows:
			var p: Vector3 = section(curves[row.id],bounds.position.y-depth)
			if p.is_finite():
				sections.append({"id":row.id,"u":p.z})
		if sections.size()<MIN_GROUP:
			continue
		sections.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
			return a.u<b.u if a.u!=b.u else a.id<b.id)
		var cutoff: float = sections[floori((sections.size()-1)*0.90)].u
		for entry: Dictionary in sections:
			if entry.u>=cutoff:
				protected[entry.id]=true
	return protected

static func _summary(rows: Array) -> Dictionary:
	var values: Array[float] = []
	for row: Dictionary in rows:
		values.append(row.u)
	values.sort()
	if values.is_empty():
		return {"n":0,"p10":0.0,"p90":0.0,"width80_mm":0.0,"gap95_mm":0.0,"max_gap_mm":0.0}
	var gaps: Array[float] = []
	var largest: float = -1.0
	var largest_index: int = 0
	for i: int in range(1,values.size()):
		var gap: float = (values[i]-values[i-1])*1000.0
		gaps.append(gap)
		if gap>largest:
			largest=gap
			largest_index=i
	gaps.sort()
	var p10: float = values[floori((values.size()-1)*0.10)]
	var p90: float = values[floori((values.size()-1)*0.90)]
	return {"n":values.size(),"p10":p10,"p90":p90,"width80_mm":(p90-p10)*1000.0,"gap95_mm":gaps[floori((gaps.size()-1)*0.95)] if not gaps.is_empty() else 0.0,"max_gap_mm":gaps[-1] if not gaps.is_empty() else 0.0,"max_gap_bounds_mm":[values[maxi(0,largest_index-1)]*1000.0,values[largest_index]*1000.0],"max_gap_rank":float(largest_index)/float(values.size())}

static func _summaries(groups: Array) -> Array:
	var result: Array = []
	for rows: Array in groups:
		result.append(_summary(rows))
	return result

static func apply(strands: Dictionary,_samples: Dictionary,positions: PackedVector3Array,_normals: PackedVector3Array,_guides: Dictionary,surface: RefCounted,strength: float = 1.0) -> Dictionary:
	if surface==null or not surface.has_method("prepare_contacts") or not surface.has_method("segment_contact") or not surface.prepare_contacts() or positions.size()!=768 or not is_finite(strength) or strength<0.0 or strength>1.0:
		return {}
	if strands.get("omitted",1)!=0 or strands.get("attached",1)!=0 or not strands.get("curves") is Dictionary:
		return {}
	for id: Variant in strands.curves:
		if not id is int or id<0 or not strands.curves[id] is PackedVector3Array or strands.curves[id].size()<2:
			return {}
		for point: Vector3 in strands.curves[id]:
			if not point.is_finite():
				return {}
	var bounds := AABB(positions[0],Vector3.ZERO)
	for p: Vector3 in positions:
		if not p.is_finite():
			return {}
		bounds=bounds.expand(p)
	if not bounds.has_volume():
		return {}
	var groups: Array = _groups(strands.curves,bounds,surface)
	var offsets: Array = []
	var protected_count: int = 0
	for group_id: int in groups.size():
		var rows: Array = groups[group_id]
		if group_id>=2:
			var protected: Dictionary = _profile_protected(rows,strands.curves,bounds)
			protected_count+=protected.size()
			rows=rows.filter(func(row: Dictionary) -> bool: return not protected.has(row.id))
		offsets.append(rank_offsets(rows))
	var result: Dictionary = strands.duplicate()
	var curves: Dictionary = strands.curves.duplicate()
	var eligible: int = 0
	var changed: int = 0
	var refused: int = 0
	var collision_refused: int = 0
	var max_shift: float = 0.0
	var max_arc_delta: float = 0.0
	for id: int in curves:
		var a: PackedVector3Array = strands.curves[id]
		var ear_delta: float = float(offsets[0].get(id,0.0))+float(offsets[1].get(id,0.0))
		var bank_delta: float = float(offsets[3].get(id,0.0))-float(offsets[2].get(id,0.0))
		if absf(ear_delta)+absf(bank_delta)<0.00005:
			continue
		eligible+=1
		var b: PackedVector3Array = a.duplicate()
		var arc: float = a[0].distance_to(a[1])
		var max_delta: float = 0.0
		for i: int in range(2,a.size()):
			arc+=a[i-1].distance_to(a[i])
			var h: float = a[i].y-bounds.position.y
			# Temporal correction disappears before the shoulder; chest
			# correction freezes below release so the free tail is unchanged.
			var ear_weight: float = smoothstep(-0.035,EAR_HEIGHT,h)*(1.0-smoothstep(EAR_HEIGHT,0.100,h))
			var bank_weight: float = smoothstep(0.055,BANK_DEPTH,-h)
			var delta: Vector3 = Vector3(bank_delta*bank_weight,0,ear_delta*ear_weight)*smoothstep(0.010,0.060,arc)*strength
			b[i]+=delta
			max_delta=maxf(max_delta,delta.length())
		var old_arc: float = 0.0
		var new_arc: float = 0.0
		var valid: bool = true
		for i: int in range(1,a.size()):
			var old_edge: float = a[i].distance_to(a[i-1])
			var new_edge: float = b[i].distance_to(b[i-1])
			old_arc+=old_edge
			new_arc+=new_edge
			valid=valid and b[i].is_finite() and new_edge>=0.000001 and new_edge>=old_edge*0.85 and new_edge<=old_edge*1.15
			if i>1:
				valid=valid and (b[i]-b[i-1]).angle_to(b[i-1]-b[i-2])<=1.50
		if not valid or absf(new_arc-old_arc)>0.002:
			refused+=1
			continue
		if not Guard.accepts_deformation(a,b,surface):
			refused+=1
			collision_refused+=1
			continue
		if max_delta<0.00005:
			continue
		curves[id]=b
		changed+=1
		max_shift=maxf(max_shift,max_delta)
		max_arc_delta=maxf(max_arc_delta,absf(new_arc-old_arc))
	result.curves=curves
	result.sheet_eligible=eligible
	result.sheet_changed=changed
	result.sheet_refused=refused
	result.sheet_collision_refused=collision_refused
	result.sheet_max_shift_mm=max_shift*1000.0
	result.sheet_max_arc_delta_mm=max_arc_delta*1000.0
	result.sheet_profile_protected=protected_count
	result.sheet_sections_before=_summaries(groups)
	result.sheet_sections_after=_summaries(_groups(curves,bounds,surface))
	return result
