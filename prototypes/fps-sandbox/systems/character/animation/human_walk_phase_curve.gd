extends RefCounted
## Single source of truth for the Walk phase-key interpolation.
##
## The input is the 47 unique correction keys for one side/identity. The cubic
## is a cyclic monotone Hermite: Fritsch-Carlson interior slopes and equal zero
## seam slopes, so it is C1, non-negative and non-overshooting for non-negative
## keys. The linear function is retained only as the standalone comparator.

const EPSILON := 0.000001


func linear_at(phase: float, values: PackedFloat32Array) -> float:
	if values.is_empty():
		return 0.0
	var count := values.size()
	var position := clampf(phase, 0.0, 1.0) * float(count)
	var index := mini(int(floor(position)), count - 1)
	var next := (index + 1) % count
	var fraction := clampf(position - float(index), 0.0, 1.0)
	if fraction < EPSILON:
		fraction = 0.0
	elif 1.0 - fraction < EPSILON:
		fraction = 0.0
		index = next
		next = (index + 1) % count
	return lerpf(values[index], values[next], fraction)


func build(values: PackedFloat32Array) -> Dictionary:
	var count := values.size()
	if count == 0:
		return {"values": values, "slopes": PackedFloat32Array()}
	var secants := PackedFloat32Array()
	for index: int in count:
		secants.append((values[(index + 1) % count] - values[index]) * float(count))
	var slopes := PackedFloat32Array()
	slopes.resize(count)
	for index: int in count:
		var previous := (index - 1 + count) % count
		if secants[previous] * secants[index] <= 0.0:
			slopes[index] = 0.0
		else:
			slopes[index] = 2.0 * secants[previous] * secants[index] / (secants[previous] + secants[index])
	slopes[0] = 0.0
	slopes[count - 1] = 0.0
	return {"values": values, "slopes": slopes}


func cubic_at(phase: float, curve: Dictionary) -> float:
	var values: PackedFloat32Array = curve["values"]
	if values.is_empty():
		return 0.0
	var slopes: PackedFloat32Array = curve["slopes"]
	var count := values.size()
	var position := snappedf(clampf(phase, 0.0, 1.0) * float(count), EPSILON)
	var index := mini(int(floor(position)), count - 1)
	var fraction := clampf(position - float(index), 0.0, 1.0)
	var next := (index + 1) % count
	if fraction < EPSILON:
		fraction = 0.0
	elif 1.0 - fraction < EPSILON:
		fraction = 0.0
		index = next
		next = (index + 1) % count
	var h := 1.0 / float(count)
	var t2 := fraction * fraction
	var t3 := t2 * fraction
	var h00 := 2.0 * t3 - 3.0 * t2 + 1.0
	var h10 := t3 - 2.0 * t2 + fraction
	var h01 := -2.0 * t3 + 3.0 * t2
	var h11 := t3 - t2
	return h00 * values[index] + h10 * h * slopes[index] \
		+ h01 * values[next] + h11 * h * slopes[next]
