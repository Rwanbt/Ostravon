class_name TrunkDamageGrid
extends RefCounted

## Localised cut state for one trunk: a cylindrical grid of angular sectors by
## vertical bands. Every cell keeps its own capped damage and the first real
## impact point recorded there, so a notch never drifts; felling reads the
## aggregate of the cells instead, which keeps local progression and the
## change-of-state condition independent.

const SECTORS := 8
const BANDS := 6
## Reachable cut zone of the lab trunk, in metres: matches the standing
## collider, above which a strike is refused rather than mapped to no cell.
## Default reachable cut zone of the shipped pine. A tree contract sets the
## real value per trunk through `top`.
const TRUNK_TOP := 2.4
## A cell saturates on its own while the aggregate below decides the fall:
## four points anywhere release the trunk, so chopping one spot still works
## even though that spot stops growing visually.
const CELL_CAPACITY := 4.0

var sectors: int
var bands: int
var top := TRUNK_TOP
var _damage := PackedFloat32Array()
var _points := PackedVector3Array()


func _init(sectors: int = SECTORS, bands: int = BANDS, top_m: float = TRUNK_TOP) -> void:
	self.sectors = maxi(sectors, 3)
	self.bands = maxi(bands, 1)
	self.top = maxf(top_m, 0.1)
	_damage.resize(self.sectors * self.bands)
	_damage.fill(0.0)
	_points.resize(self.sectors * self.bands)


func cell_count() -> int:
	return _damage.size()


func cell_at(local_point: Vector3) -> int:
	if local_point.y < 0.0 or local_point.y > top:
		return -1
	var angle := atan2(local_point.z, local_point.x)
	var sector := int(floor((angle + PI) / TAU * sectors)) % sectors
	var band := clampi(int(local_point.y / top * bands), 0, bands - 1)
	return band * sectors + sector


func damage(cell: int) -> float:
	if cell < 0 or cell >= _damage.size():
		return 0.0
	return _damage[cell]


## First recorded impact of the cell, in trunk-local metres. Repeated hits on
## the same cell keep it, which is what stops damage from sliding around.
func point(cell: int) -> Vector3:
	if cell < 0 or cell >= _points.size():
		return Vector3.ZERO
	return _points[cell]


## Adds one point of damage, saturated at CELL_CAPACITY, and returns what was
## actually added so callers can tell a saturated cell from a fresh one.
func record(cell: int, local_point: Vector3) -> float:
	if cell < 0 or cell >= _damage.size():
		return 0.0
	var added := minf(1.0, CELL_CAPACITY - _damage[cell])
	if added <= 0.0:
		return 0.0
	_damage[cell] += added
	if _points[cell] == Vector3.ZERO:
		_points[cell] = local_point
	return added


## Cell plus its angular and vertical neighbours: a cut that spreads reads as
## one damaged zone instead of isolated dents.
func group_damage(cell: int) -> float:
	if cell < 0 or cell >= _damage.size():
		return 0.0
	var sector := cell % sectors
	var band := int(cell / float(sectors))
	var total := _damage[cell]
	for offset: int in [-1, 1]:
		total += _damage[band * sectors + wrapi(sector + offset, 0, sectors)]
		var neighbour_band := band + offset
		if neighbour_band >= 0 and neighbour_band < bands:
			total += _damage[neighbour_band * sectors + sector]
	return total


func total_damage() -> float:
	var total := 0.0
	for value in _damage:
		total += value
	return total


func aggregate_ratio(felling_total: float) -> float:
	if felling_total <= 0.0:
		return 0.0
	return total_damage() / felling_total


func damaged_cells() -> int:
	var count := 0
	for value in _damage:
		if value > 0.0:
			count += 1
	return count


## Horizontal direction of the damaged zone, damage weighted. The trunk tips
## away from where it was actually cut instead of following the last hit alone.
func damage_bias() -> Vector3:
	var sum := Vector3.ZERO
	for cell in range(_damage.size()):
		if _damage[cell] <= 0.0:
			continue
		var radial := Vector3(_points[cell].x, 0.0, _points[cell].z)
		if radial.is_zero_approx():
			continue
		sum += radial.normalized() * _damage[cell]
	if sum.is_zero_approx():
		return Vector3.ZERO
	return sum.normalized()
