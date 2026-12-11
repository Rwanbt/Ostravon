class_name BotTraversal
extends RefCounted
## Optional arena-specific links. The actor traverses them exclusively through
## the normal movement intent, parkour and jump-pad mechanics.
const ParkourPlan = preload("res://player/fps_parkour_trajectory.gd")
enum Kind { NONE, VAULT, LIFT, MANTLE, DROP }
enum Phase { APPROACH, ENTER, EXECUTE }
var kind := Kind.NONE
var phase := Phase.APPROACH
var entry := Vector3.ZERO
var landing := Vector3.ZERO
var heading := Vector3.ZERO
var destination := Vector3.ZERO
var approach := PackedVector3Array()
var age := 0.0
var launched := false
var entered := false
var result := 0
var jump := false
var _links: Array[Dictionary] = []


func build(arena: Node3D) -> void:
	_links.clear()
	for node in arena.get_tree().get_nodes_in_group(ArenaJumpPad.GROUP):
		var pad := node as ArenaJumpPad
		if not arena.is_ancestor_of(pad):
			continue
		var forward := pad.global_basis * pad.direction
		forward.y = 0.0
		forward = forward.normalized()
		var end := pad.global_position + forward * 5.8
		end.y = 3.24
		_links.append({"kind": Kind.LIFT, "entry": pad.global_position - forward * 1.55,
			"landing": end, "heading": forward, "center": pad.global_position})
	# Arena vault obstacles are authored CSG shapes; derive both directions
	# from their actual thin axis and dimensions rather than teleport markers.
	for path in ["Courtyard/NorthVault", "Courtyard/SouthVault", "Courtyard/NorthLowWall", "Courtyard/SouthLowWall"]:
		var obstacle := arena.get_node_or_null(path) as CSGBox3D
		if obstacle == null:
			continue
		var thin_x := obstacle.size.x < obstacle.size.z
		var axis := obstacle.global_basis.x if thin_x else obstacle.global_basis.z
		var half := (obstacle.size.x if thin_x else obstacle.size.z) * 0.5
		for sign_value: float in [-1.0, 1.0]:
			var forward := axis * sign_value
			var center := obstacle.global_position
			center.y -= obstacle.size.y * 0.5
			_links.append({"kind": Kind.VAULT, "entry": center - forward * (half + 0.95),
				"landing": center + forward * (half + 0.95), "heading": forward,
				"center": center})


	# Utility chests offer an actual 1.30 m high firing perch. Every ascent
	# has a reverse, controlled descent; never strand the actor on an island.
	for path in ["PvpRoutes/NorthUtilityChest", "PvpRoutes/SouthUtilityChest"]:
		var chest := arena.get_node_or_null(path) as CSGBox3D
		if chest == null:
			continue
		var top := chest.global_position + Vector3.UP * (chest.size.y * 0.5 + 0.04)
		var base := chest.global_position - Vector3.UP * chest.size.y * 0.5
		for side: float in [-1.0, 1.0]:
			var forward := chest.global_basis.z * side
			var foot := base - forward * (chest.size.z * 0.5 + 0.95)
			_links.append({"kind": Kind.MANTLE, "entry": foot, "landing": top,
				"heading": forward, "center": chest.global_position})
			_links.append({"kind": Kind.DROP, "entry": top, "landing": foot,
				"heading": -forward, "center": chest.global_position})


func clear() -> void:
	kind = Kind.NONE
	approach.clear()
	phase = Phase.APPROACH
	age = 0.0
	launched = false
	entered = false
	result = 0
	jump = false


func active() -> bool:
	return kind != Kind.NONE


func choose(body: FpsController, nav: BotNavigation, goal: Vector3,
		ordinary: PackedVector3Array, willingness: float) -> bool:
	clear()
	var start := body.global_position
	var on_perch := is_perch(start)
	var to_perch := is_perch(goal)
	var best := INF if on_perch or to_perch or ordinary.is_empty() else _length(start, ordinary)
	var choice: Dictionary = {}
	var selected_route := PackedVector3Array()
	for link: Dictionary in _links:
		var action: Kind = link.kind
		var from: Vector3 = link.entry
		var to: Vector3 = link.landing
		if on_perch:
			if action != Kind.DROP or from.distance_to(start) > 0.9 or to_perch:
				continue
		elif to_perch:
			if action != Kind.MANTLE or to.distance_to(goal) > 0.9:
				continue
		elif action in [Kind.MANTLE, Kind.DROP]:
			continue
		if action == Kind.LIFT and (goal.y < 2.8 or start.y > 1.0):
			continue
		if action == Kind.VAULT and (absf(goal.y - start.y) > 0.7 or start.distance_to(from) > 8.0):
			continue
		if start.distance_to(from) > 15.0 or goal.distance_to(to) > 15.0:
			continue
		# Candidate cost must beat walking; high mobility profiles tolerate a
		# modest lift detour to gain elevation quickly.
		var first := PackedVector3Array([from]) if action == Kind.DROP else nav.path(start, from)
		var second := PackedVector3Array([to]) if action == Kind.MANTLE else nav.path(to, goal)
		if first.is_empty() or second.is_empty():
			continue
		var cost := _length(start, first) + first[-1].distance_to(from) + _length(to, second)
		cost += 5.0 if action == Kind.LIFT else 2.0
		if action == Kind.LIFT:
			cost -= 4.0 * willingness
		if cost >= best:
			continue
		best = cost
		choice = link
		selected_route = first
	if choice.is_empty():
		return false
	kind = choice.kind
	entry = choice.entry
	landing = choice.landing
	heading = choice.heading
	destination = goal
	approach = selected_route
	if approach[-1].distance_to(entry) > 0.05:
		approach.append(entry)
	return true


func is_perch(point: Vector3) -> bool:
	for link: Dictionary in _links:
		if link.kind == Kind.MANTLE and (link.landing as Vector3).distance_to(point) < 0.95 and absf(point.y - (link.landing as Vector3).y) < 0.22:
			return true
	return false


func perch_point(body: FpsController, threat: Vector3, nav: BotNavigation) -> Variant:
	var best: Variant = null
	var score := -INF
	for link: Dictionary in _links:
		if link.kind != Kind.MANTLE:
			continue
		var point: Vector3 = link.landing
		var travel := body.global_position.distance_to(link.entry)
		var distance := point.distance_to(threat)
		if travel > 10.0 or distance < 5.0 or distance > 23.0:
			continue
		if not BotPerception.clear_line(body, point + Vector3.UP * 1.45, threat):
			continue
		if nav.path(body.global_position, link.entry).is_empty():
			continue
		var value := 5.0 - travel * 0.4 - absf(distance - 12.0) * 0.2
		if value > score:
			score = value
			best = point
	return best


func _length(start: Vector3, route: PackedVector3Array) -> float:
	var total := 0.0
	var last := start
	for point: Vector3 in route:
		total += point.distance_to(last)
		last = point
	return total


func movement(body: FpsController, delta: float) -> Vector3:
	age += delta
	jump = false
	var position := body.global_position
	if age > 9.0:
		result = -1
		return Vector3.ZERO
	if phase == Phase.APPROACH:
		while not approach.is_empty():
			var offset := approach[0] - position
			if Vector2(offset.x, offset.z).length() > (0.25 if approach.size() == 1 else 0.65) or absf(offset.y) > 1.0:
				return Vector3(offset.x, 0, offset.z).limit_length()
			approach.remove_at(0)
		phase = Phase.ENTER
		age = 0.0
	if phase == Phase.ENTER:
		if kind == Kind.DROP:
			if not body.is_on_floor() and position.y < entry.y - 0.12:
				phase = Phase.EXECUTE
				age = 0.0
			else:
				if age > 2.5:
					result = -1
				return heading * 0.75
		elif kind == Kind.LIFT:
			if not body.is_on_floor() and body.velocity.y > 5.0:
				launched = true
				phase = Phase.EXECUTE
				age = 0.0
			else:
				if age > 2.5:
					result = -1
				return heading * 0.75
		else:
			if body.is_parkouring():
				entered = true
				phase = Phase.EXECUTE
				age = 0.0
			else:
				if age > 1.6:
					result = -1
					return Vector3.ZERO
				if body.is_on_floor() and (-body.global_basis.z).dot(heading) > 0.96 and not entered:
					if _can_parkour(body):
						jump = true
						entered = true
					else:
						return heading * 0.35
				return heading * 0.65
	if phase == Phase.EXECUTE:
		if kind == Kind.MANTLE:
			if not body.is_parkouring():
				result = 1 if position.distance_to(landing) < 0.65 and body.is_on_floor() else -1
			return Vector3.ZERO
		if kind == Kind.DROP:
			if body.is_on_floor() and age > 0.10:
				result = 1 if absf(position.y - landing.y) < 0.3 and position.distance_to(landing) < 1.6 else -1
				return Vector3.ZERO
			var flat := landing - position
			flat.y = 0.0
			return (flat * 1.4).limit_length()
		if kind == Kind.VAULT:
			if not body.is_parkouring():
				result = 1 if (position - landing).dot(heading) > -0.75 and body.is_on_floor() else -1
			return Vector3.ZERO
		if body.is_on_floor() and age > 0.15:
			result = 1 if position.y > 2.8 and position.distance_to(landing) < 3.5 else -1
			return Vector3.ZERO
		var error := landing - position
		error.y = 0.0
		# Air control remains bounded by the same controller acceleration.
		return (error * 0.55).limit_length()
	return Vector3.ZERO


func _can_parkour(body: FpsController) -> bool:
	var plan := ParkourPlan.new()
	plan.vault_min_height = body.vault_min_height
	plan.vault_max_height = body.vault_max_height
	plan.vault_max_depth = body.vault_max_depth
	plan.detect_distance = body.vault_detect_distance
	plan.vault_duration = body.vault_duration
	plan.momentum_keep = body.vault_momentum_keep
	plan.mantle_max_height = body.mantle_max_height
	plan.mantle_min_depth = body.mantle_min_depth
	plan.mantle_duration = body.mantle_duration
	var radius := ((body.get_node("Capsule") as CollisionShape3D).shape as CapsuleShape3D).radius
	var expected := ParkourPlan.Action.MANTLE if kind == Kind.MANTLE else ParkourPlan.Action.VAULT
	return plan.fit(body, heading, radius, maxf(0.0, body.get_real_velocity().dot(heading))) and plan.action == expected
