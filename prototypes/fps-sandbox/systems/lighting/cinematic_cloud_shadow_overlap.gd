extends RefCounted
## Experimental exact rectangle partition in light-ray coordinates. Keep the
## sunward caster where footprints overlap. Only safe when every caster uses
## the same optical classification along the current sun ray; the caller must
## reject stale solar snapshots and in-slab casters. Guard strips intentionally
## preserve a small overlap at clipping boundaries.
const GUARD:=0.035
const MAX_TILES:=121
const MAX_PIECES:=8192
const MIN_SUN_Y:=0.05

static func subtract(rect:Rect2,covered:Rect2)->Array[Rect2]:
	var intersection:=rect.intersection(covered)
	if not intersection.has_area(): return [rect]
	var out:Array[Rect2]=[]
	for piece in [Rect2(rect.position,Vector2(intersection.position.x-rect.position.x,rect.size.y)),
		Rect2(Vector2(intersection.end.x,rect.position.y),Vector2(rect.end.x-intersection.end.x,rect.size.y)),
		Rect2(Vector2(intersection.position.x,rect.position.y),Vector2(intersection.size.x,intersection.position.y-rect.position.y)),
		Rect2(Vector2(intersection.position.x,intersection.end.y),Vector2(intersection.size.x,rect.end.y-intersection.end.y))]:
		if piece.has_area(): out.append(piece)
	return out

static func partition(positions:Array[Vector3],size:float,sun:Vector3)->Array:
	if positions.is_empty() or positions.size()>MAX_TILES or not is_finite(size) or size<=2.0*GUARD or not sun.is_finite() or sun.normalized().y<=MIN_SUN_Y: return []
	var slope:=Vector2(sun.x,sun.z)/sun.y
	var footprints:Array[Rect2]=[]
	var order:Array[int]=[]
	var results:Array=[]
	for i in positions.size():
		var p:=positions[i]
		if not p.is_finite(): return []
		footprints.append(Rect2(Vector2(p.x,p.z)-slope*p.y-Vector2.ONE*size*0.5,Vector2.ONE*size))
		order.append(i)
		results.append([])
	order.sort_custom(func(a:int,b:int)->bool: return positions[a].y>positions[b].y if positions[a].y!=positions[b].y else a<b)
	var previous:Array[Rect2]=[]
	var total:=0
	for i in order:
		var pieces:Array[Rect2]=[footprints[i]]
		for rect in previous:
			var cut:=rect.grow(-GUARD)
			if not cut.has_area(): continue
			var next:Array[Rect2]=[]
			for piece in pieces:
				next.append_array(subtract(piece,cut))
				if next.size()+total>MAX_PIECES: return []
			pieces=next
			if pieces.is_empty(): break
		previous.append(footprints[i])
		# Store rectangles relative to the original tile, in its own plane.
		var origin:=footprints[i].get_center()
		var local:Array[Rect2]=[]
		for piece in pieces: local.append(Rect2(piece.position-origin,piece.size))
		results[i]=local
		total+=local.size()
	return results

static func mesh_for(pieces:Array)->ArrayMesh:
	var mesh:=ArrayMesh.new()
	if pieces.is_empty(): return mesh
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	for r:Rect2 in pieces:
		var a:=Vector3(r.position.x,0,r.position.y)
		var b:=Vector3(r.end.x,0,r.position.y)
		var c:=Vector3(r.end.x,0,r.end.y)
		var d:=Vector3(r.position.x,0,r.end.y)
		# Godot clockwise front faces as viewed from above (same as PlaneMesh).
		vertices.append_array(PackedVector3Array([a,b,c,a,c,d]))
		normals.append_array(PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP]))
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
