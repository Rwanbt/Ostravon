extends RefCounted
## A reproducible, isolated teaching fixture on real follicles. No production
## haircut or collision guarantee; the same authoring operation is used.
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Braid = preload("res://systems/character/groom/editing/guide_braid.gd")

static func create(backend: RefCounted) -> Dictionary:
	var fitted: Dictionary = backend.fitted
	var desired := Vector3(0,-0.62,-0.78).normalized()
	var roots: Array[int] = []
	for id: int in fitted.positions.size():
		if fitted.normals[id].dot(desired)>0.88:
			roots.append(id)
	roots.sort_custom(func(a: int,b: int) -> bool: return fitted.normals[a].dot(desired)>fitted.normals[b].dot(desired))
	var attempts: int = 0
	for a: int in roots.slice(0,20):
		var nearby: Array[int] = []
		for b: int in roots:
			var distance: float = fitted.positions[a].distance_to(fitted.positions[b])
			if distance>=0.005 and distance<=0.022 and fitted.normals[a].dot(fitted.normals[b])>0.94:
				nearby.append(b)
		for b: int in nearby:
			for c: int in nearby:
				if b>=c:
					continue
				var ids: Array[int] = [a,b,c]
				ids.sort()
				var sources: Array = []
				var frames: Array = []
				var document := Set.new()
				for id: int in ids:
					var frame: Transform3D = backend.follicle_frame(id)
					var axis: Vector3 = frame.basis.inverse()*desired
					var points := PackedVector3Array([Vector3.ZERO,Vector3(0,0.32/48.0,0)])
					for index: int in range(2,49):
						points.append(points[-1]+axis*(0.32/48.0))
					if not document.replace(id,points):
						return {}
					sources.append(points)
					frames.append(frame)
				attempts += 1
				var result: Dictionary = Braid.braid(sources,frames,Vector3.ZERO,3,0.006)
				if not result.is_empty():
					return {"document":document,"ids":ids,"result":result}
				if attempts>=200:
					return {}
	return {}
