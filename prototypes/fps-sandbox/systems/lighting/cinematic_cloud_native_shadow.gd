extends RefCounted
## Local tiled native shadow casters. No changes to light, receiver or environment.
const SHADER := preload("res://systems/lighting/cinematic_cloud_native_shadow.gdshader")
const Field := preload("res://systems/lighting/cinematic_cloud_field.gd")
const TILE_STEP := 24.0
const TILE_SIZE := 32.0
const CLEARANCE := 10.0
const MAX_RADIUS := 5
const MIN_SUN_Y := 0.05
const MAX_CENTER := 1000000.0

var _group: Node3D
var _material: ShaderMaterial
var _mesh: PlaneMesh
var _height_at: Callable
var _radius := 3
var _center := Vector2.ZERO
var _period := 1600.0
var _altitude := 210.0
var _layers := 1
var _enabled := false
var _sun_direction := Vector3.UP
var _coverage := 0.0
var _phase := Vector2.ZERO
var _volume_enabled := false
var _sculpted := false
var _atmospheric := false
var _cached := false
var _projection_texture:Texture2D
var _projection_sun:=Vector3.ZERO
var _soft_projection:=false

func set_soft_projection(enabled:bool)->void:
	_soft_projection=enabled
	if is_instance_valid(_material): _material.set_shader_parameter("cloud_soft_projection",enabled)

func set_projection(texture:Texture2D, baked_sun:Vector3=Vector3.ZERO)->bool:
	if not is_instance_valid(_group): return false
	if _projection_sun!=baked_sun:
		_projection_sun=baked_sun
		_material.set_shader_parameter("cloud_projection_sun",baked_sun)
	if texture==_projection_texture: return true
	_projection_texture=texture
	_cached=texture!=null
	_material.set_shader_parameter("cloud_cached_projection",_cached)
	_material.set_shader_parameter("cloud_projection",texture)
	return true

func set_volume(texture: Texture3D, base: float = 160.0, thickness: float = 100.0, sculpted: bool = false, atmospheric: bool = false) -> bool:
	if not is_instance_valid(_group): return false
	if texture != null and (not is_finite(base) or not is_finite(thickness) or thickness <= 0.0): return false
	_volume_enabled = texture != null
	_sculpted = sculpted and _volume_enabled
	_atmospheric = atmospheric and _sculpted
	_material.set_shader_parameter("cloud_atmospheric_volume", _atmospheric)
	_material.set_shader_parameter("cloud_sculpted_volume", _sculpted)
	_material.set_shader_parameter("cloud_volume_shape", _volume_enabled)
	if _volume_enabled:
		_material.set_shader_parameter("cloud_volume", texture)
		_material.set_shader_parameter("cloud_base_m", base)
		_material.set_shader_parameter("cloud_thickness_m", thickness)
	return true


## Change the reference plane without reallocating local shadow casters.
## Reject a plane below any existing proxy before changing the uniforms.
func set_geometry(texture:Texture2D,period:float,altitude:float)->bool:
	if not is_instance_valid(_group) or texture==null or not is_finite(period) or period<1.0 or not is_finite(altitude): return false
	for child:MeshInstance3D in _group.get_children():
		if child.position.y>=altitude: return false
	_material.set_shader_parameter("cloud_field",texture)
	_material.set_shader_parameter("cloud_period_m",period)
	_material.set_shader_parameter("cloud_altitude_m",altitude)
	_period=period
	_altitude=altitude
	return true


## terrain_height is a pure Callable(x:float,z:float)->float; absent means flat y=0.
## caster_layers permits the caller to isolate these tiles using light shadow masks.
static func _valid_center(center: Vector2) -> bool:
	return center.is_finite() and absf(center.x) <= MAX_CENTER and absf(center.y) <= MAX_CENTER


func start(parent: Node3D, texture: Texture2D, period: float, altitude: float, terrain_height: Callable = Callable(), center: Vector2 = Vector2.ZERO, radius: int = 3, caster_layers: int = 1) -> bool:
	if is_instance_valid(_group) or not is_instance_valid(parent) or parent.is_queued_for_deletion():
		return false
	if not is_instance_valid(texture) or texture.get_width() <= 0 or texture.get_height() <= 0:
		return false
	if not is_finite(period) or period < 1.0 or not is_finite(altitude) or not _valid_center(center):
		return false
	if radius < 0 or radius > MAX_RADIUS or caster_layers < 1 or caster_layers > 1048575:
		return false
	if not terrain_height.is_null() and not terrain_height.is_valid():
		return false
	_height_at = terrain_height
	_radius = radius
	_altitude = altitude
	_period = period
	_layers = caster_layers
	_center = _snap(center)
	var positions := _positions(_center)
	if positions.is_empty():
		return false
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("cloud_field", texture)
	_material.set_shader_parameter("cloud_period_m", period)
	_material.set_shader_parameter("cloud_altitude_m", altitude)
	_material.set_shader_parameter("cloud_soft_projection",_soft_projection)
	_mesh = PlaneMesh.new()
	_mesh.size = Vector2.ONE * TILE_SIZE
	_group = Node3D.new()
	_group.name = "CinematicNativeCloudShadows"
	_group.top_level = true
	_group.visible = false
	parent.add_child(_group)
	if _group.is_inside_tree():
		_group.global_transform = Transform3D.IDENTITY
	for position in positions:
		var tile := MeshInstance3D.new()
		tile.mesh = _mesh
		tile.material_override = _material
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		tile.layers = _layers
		# Nonzero thickness avoids an infinitesimal caster bound at grazing angles.
		tile.custom_aabb = AABB(Vector3(-TILE_SIZE * 0.5, -2.0, -TILE_SIZE * 0.5), Vector3(TILE_SIZE, 4.0, TILE_SIZE))
		tile.position = position
		_group.add_child(tile)
	return true


## Direction points toward the sun; phase uses the shared world-XZ convention.
func update(sun_direction: Vector3, coverage: float, phase: Vector2, enabled: bool = true) -> bool:
	if not is_instance_valid(_group) or not sun_direction.is_finite() or not phase.is_finite():
		return false
	if not is_finite(coverage) or coverage < 0.0 or coverage > 1.0:
		return false
	var direction := sun_direction.normalized()
	if direction.is_zero_approx() or not direction.is_finite():
		return false
	_sun_direction = direction
	_coverage = coverage
	_phase = Vector2(fposmod(phase.x, 1.0), fposmod(phase.y, 1.0))
	_enabled = enabled
	_material.set_shader_parameter("cloud_sun_direction", _sun_direction)
	_material.set_shader_parameter("cloud_coverage", _coverage)
	_material.set_shader_parameter("cloud_phase", _phase)
	_group.visible = _enabled and _coverage >= 0.06 and _sun_direction.y > MIN_SUN_Y
	return true


## Reuse the same tile objects and material; recenter only across a tile boundary.
func recenter(center: Vector2) -> bool:
	if not is_instance_valid(_group) or not _valid_center(center):
		return false
	var snapped := _snap(center)
	if snapped == _center:
		return true
	var positions := _positions(snapped)
	if positions.is_empty():
		return false
	for index in range(positions.size()):
		(_group.get_child(index) as MeshInstance3D).position = positions[index]
	_center = snapped
	return true


func state() -> Dictionary:
	return {
		"active": is_instance_valid(_group),
		"volume_enabled": _volume_enabled,
		"sculpted": _sculpted,
		"atmospheric": _atmospheric,
		"cached_projection": _cached,
		"soft_projection": _soft_projection,
		"visible": is_instance_valid(_group) and _group.visible,
		"tile_count": _group.get_child_count() if is_instance_valid(_group) else 0,
		"center": _center, "coverage": _coverage, "phase": _phase,
		"sun_direction": _sun_direction, "altitude": _altitude, "period": _period,
	}


## CPU equivalent of shader UV at a proxy point; invalid projection returns INF.
func proxy_uv(position: Vector3) -> Vector2:
	if not is_instance_valid(_group) or _sun_direction.y <= MIN_SUN_Y or position.y >= _altitude:
		return Field.INVALID_UV
	return Field.project_shadow_uv(position, _sun_direction, _altitude, _period, _phase)


func stop() -> void:
	if is_instance_valid(_group):
		_group.free()
	_group = null
	_material = null
	_mesh = null
	_height_at = Callable()
	_enabled = false
	_volume_enabled = false
	_sculpted = false
	_atmospheric = false
	_cached = false
	_projection_texture = null
	_projection_sun = Vector3.ZERO
	_coverage = 0.0
	_phase = Vector2.ZERO
	_sun_direction = Vector3.UP


static func _snap(center: Vector2) -> Vector2:
	return (center / TILE_STEP).round() * TILE_STEP


func _positions(center: Vector2) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for z in range(-_radius, _radius + 1):
		for x in range(-_radius, _radius + 1):
			var point := center + Vector2(x, z) * TILE_STEP
			var height := _tile_height(point)
			if not is_finite(height):
				return []
			positions.append(Vector3(point.x, height, point.y))
	return positions


func _tile_height(point: Vector2) -> float:
	var highest := 0.0
	if not _height_at.is_null():
		if not _height_at.is_valid():
			return INF
		highest = -INF
		# Sample the actual overlapped footprint, including corners and centre.
		for z in [-1, 0, 1]:
			for x in [-1, 0, 1]:
				var value: Variant = _height_at.call(point.x + x * TILE_SIZE * 0.5, point.y + z * TILE_SIZE * 0.5)
				if not (value is float or value is int) or not is_finite(float(value)):
					return INF
				highest = maxf(highest, float(value))
	var height := highest + CLEARANCE
	return height if height < _altitude and absf(height) <= MAX_CENTER else INF
