extends RefCounted
## Review-only cast concrete facade, X centered, Y floor-up, front Z=0.
## Recesses are geometry, not painted lines. No physics or structural claim.
## One mesh/material; metric UVs and tangent frames on all faces.
const DEFAULTS := {"thickness":0.22,"panel_width":0.8,"panel_height":1.2,
	"joint_width":0.012,"joint_depth":0.008,"chamfer":0.003,
	"ties":true,"tie_radius":0.014,"tie_depth":0.014}
const MAX_PANELS := 256
const MAX_TRIANGLES := 30000


static func _number(value: Variant,lo: float,hi: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=lo and float(value)<=hi


static func build(width: float,height: float,material: Material,options: Dictionary = {}) -> Node3D:
	if material==null or not _number(width,0.3,24.0) or not _number(height,0.3,12.0):
		return null
	var cfg := DEFAULTS.duplicate()
	for key: Variant in options:
		if not cfg.has(key):
			return null
		cfg[key] = options[key]
	for spec: Array in [["thickness",0.08,0.6],["panel_width",0.3,3.0],["panel_height",0.3,3.0],
			["joint_width",0.004,0.025],["joint_depth",0.003,0.018],["chamfer",0.001,0.006],
			["tie_radius",0.008,0.025],["tie_depth",0.005,0.025]]:
		if not _number(cfg[spec[0]],spec[1],spec[2]):
			return null
	if not cfg["ties"] is bool or cfg["chamfer"]>=cfg["joint_width"]*0.5 or cfg["chamfer"]>=cfg["joint_depth"]:
		return null
	var cols := maxi(1,ceili(width/float(cfg["panel_width"])))
	var rows := maxi(1,ceili(height/float(cfg["panel_height"])))
	if cols*rows>MAX_PANELS:
		return null
	var cell_w := width/cols
	var cell_h := height/rows
	var half_joint := float(cfg["joint_width"])*0.5
	var inset := half_joint+float(cfg["chamfer"])
	if minf(cell_w,cell_h)<=2.0*inset+0.12:
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tie_count := 0
	for y: int in rows:
		for x: int in cols:
			# Shared boundaries derived from exactly the same expressions.
			var x0 := -width*0.5+x*cell_w
			var x1 := -width*0.5+(x+1)*cell_w
			var y0 := y*cell_h
			var y1 := (y+1)*cell_h
			var cell := Rect2(Vector2(x0,y0),Vector2(x1-x0,y1-y0))
			tie_count += _panel(surface,cell,cfg)
	var outer := Rect2(-width*0.5,0,width,height)
	var front := _rect_ring(outer,-float(cfg["joint_depth"]))
	var back := _rect_ring(outer,-float(cfg["thickness"]))
	# Back and external returns only. No full front backing overlapping holes.
	_quad(surface,back,Vector3.FORWARD)
	var outward := [Vector3.DOWN,Vector3.RIGHT,Vector3.UP,Vector3.LEFT]
	for i: int in 4:
		var j := (i+1)%4
		_quad(surface,[front[i],front[j],back[j],back[i]],outward[i])
	surface.generate_tangents()
	var mesh := surface.commit()
	if mesh==null or mesh.surface_get_array_len(0)/3>MAX_TRIANGLES:
		return null
	var wall := Node3D.new()
	wall.name = "MineralJointFacade"
	var instance := MeshInstance3D.new()
	instance.name = "Panels"
	instance.mesh = mesh
	instance.material_override = material
	wall.add_child(instance)
	wall.set_meta("panel_count",cols*rows)
	wall.set_meta("panel_columns",cols)
	wall.set_meta("panel_rows",rows)
	wall.set_meta("tie_count",tie_count)
	wall.set_meta("triangle_count",mesh.surface_get_array_len(0)/3)
	return wall


static func _rect_ring(r: Rect2,z: float) -> Array[Vector3]:
	return [Vector3(r.position.x,r.position.y,z),Vector3(r.end.x,r.position.y,z),
		Vector3(r.end.x,r.end.y,z),Vector3(r.position.x,r.end.y,z)]


static func _join_rings(surface: SurfaceTool,a: Array[Vector3],b: Array[Vector3]) -> void:
	for i: int in a.size():
		var j := (i+1)%a.size()
		_quad(surface,[a[i],a[j],b[j],b[i]],Vector3.BACK)


static func _panel(surface: SurfaceTool,cell: Rect2,cfg: Dictionary) -> int:
	var depth := float(cfg["joint_depth"])
	var half_joint := float(cfg["joint_width"])*0.5
	var chamfer := float(cfg["chamfer"])
	var base := cell.grow(-half_joint)
	var face := base.grow(-chamfer)
	# Adjacent half-width seam floors meet exactly, with no overlapping faces.
	_join_rings(surface,_rect_ring(cell,-depth),_rect_ring(base,-depth))
	_join_rings(surface,_rect_ring(base,-depth),_rect_ring(face,-chamfer))
	# A final narrow bevel gives the lip a true 45-degree transition.
	var inner := face.grow(-chamfer)
	_join_rings(surface,_rect_ring(face,-chamfer),_rect_ring(inner,0.0))
	if not cfg["ties"] or minf(inner.size.x,inner.size.y)<0.32:
		_quad(surface,_rect_ring(inner,0.0),Vector3.BACK)
		return 0
	var count := 2 if inner.size.y>=0.95 else 1
	for i: int in count:
		var y0 := inner.position.y+i*inner.size.y/count
		var y1 := inner.position.y+(i+1)*inner.size.y/count
		_tie(surface,Rect2(inner.position.x,y0,inner.size.x,y1-y0),
			float(cfg["tie_radius"]),float(cfg["tie_depth"]))
	return count


static func _oct_ring(center: Vector2,radius: float,z: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for i: int in 8:
		var angle := -3.0*PI/4.0+i*PI/4.0
		result.append(Vector3(center.x+cos(angle)*radius,center.y+sin(angle)*radius,z))
	return result


static func _tie(surface: SurfaceTool,r: Rect2,radius: float,depth: float) -> void:
	var c := r.get_center()
	var outer: Array[Vector3] = [Vector3(r.position.x,r.position.y,0),Vector3(c.x,r.position.y,0),
		Vector3(r.end.x,r.position.y,0),Vector3(r.end.x,c.y,0),Vector3(r.end.x,r.end.y,0),
		Vector3(c.x,r.end.y,0),Vector3(r.position.x,r.end.y,0),Vector3(r.position.x,c.y,0)]
	var lip := _oct_ring(c,radius,0.0)
	var bottom := _oct_ring(c,radius*0.55,-depth)
	_join_rings(surface,outer,lip)
	_join_rings(surface,lip,bottom)
	for i: int in 8:
		_triangle(surface,Vector3(c.x,c.y,-depth),bottom[i],bottom[(i+1)%8],Vector3.BACK)


static func _quad(surface: SurfaceTool,q: Array[Vector3],outward: Vector3) -> void:
	_triangle(surface,q[0],q[1],q[2],outward)
	_triangle(surface,q[0],q[2],q[3],outward)


static func _triangle(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,outward: Vector3) -> void:
	var cross := (b-a).cross(c-a)
	var flip := cross.dot(outward)>0.0
	var normal := cross.normalized()*(-1.0 if not flip else 1.0)
	# Project a world-stable reference into each plane: metric, not
	# normalized triangle UVs. Front and seam floor share exact phase.
	var axis_u := Vector3.RIGHT-normal*normal.x
	if axis_u.length_squared()<0.0001:
		axis_u = Vector3.DOWN-normal*normal.dot(Vector3.DOWN)
	axis_u = axis_u.normalized()
	var axis_v := -normal.cross(axis_u)
	var points := [a,c,b] if flip else [a,b,c]
	for p: Vector3 in points:
		surface.set_normal(normal)
		surface.set_uv(Vector2(p.dot(axis_u),p.dot(axis_v)))
		surface.add_vertex(p)
