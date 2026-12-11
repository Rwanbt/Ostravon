extends RefCounted
## Screen-space guide picking in the stationary authoring pose. Occlusion is
## tested against the actual morphed upper-body mesh (not physics capsules).
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")

static func pick(camera: Camera3D, body: MeshInstance3D, surface: PickSurface, curves: Dictionary[int,PackedVector3Array], mouse: Vector2, radius: float) -> Dictionary:
	if camera==null or body==null or surface==null or not mouse.is_finite() or not is_finite(radius) or radius<=0.0:
		return {}
	var hits: Dictionary = {}
	var nearest_depth: float = INF
	var eye: Vector3 = body.to_local(camera.global_position)
	for id: int in curves:
		var points: PackedVector3Array = curves[id]
		var best_distance: float = radius
		var best: Dictionary = {}
		# Pick segments rather than sparse control points.
		for index: int in range(1,points.size()):
			var a: Vector3 = body.to_global(points[index-1])
			var b: Vector3 = body.to_global(points[index])
			if camera.is_position_behind(a) or camera.is_position_behind(b):
				continue
			var screen_a: Vector2 = camera.unproject_position(a)
			var screen_b: Vector2 = camera.unproject_position(b)
			var edge: Vector2 = screen_b-screen_a
			var u: float = 0.0 if edge.length_squared()<0.000001 else clampf((mouse-screen_a).dot(edge)/edge.length_squared(),0.0,1.0)
			var distance: float = mouse.distance_to(screen_a+edge*u)
			if distance>=best_distance:
				continue
			var depth_a: float = -camera.to_local(a).z
			var depth_b: float = -camera.to_local(b).z
			# Perspective-correct interpolation along the spatial segment.
			var denominator: float = depth_b*(1.0-u)+depth_a*u
			if denominator<=0.000001:
				continue
			var t: float = u*depth_a/denominator
			var p: Vector3 = points[index-1].lerp(points[index],t)
			if surface.occluded(eye,p):
				continue
			var depth: float = lerpf(depth_a,depth_b,t)
			best_distance = distance
			best = {"segment":index,"t":t,"handle":clampi(index-1+roundi(t),2,points.size()-1),"depth":depth,"point":p,"falloff":smoothstep(0.0,1.0,1.0-distance/radius)}
		if not best.is_empty():
			hits[id] = best
			nearest_depth = minf(nearest_depth,best.depth)
	# Avoid combing distant layers behind the visible brush contact. The
	# body-occlusion check above remains authoritative for the opaque surface.
	for id: int in hits.keys():
		if hits[id].depth>nearest_depth+0.065:
			hits.erase(id)
	return hits
