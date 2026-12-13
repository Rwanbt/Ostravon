extends RefCounted
## Shared linear cloud density. Generate once, then upload one ImageTexture for sky and ground.

const RESOLUTION := 512
const DEFAULT_SEED := 2026
const INVALID_UV := Vector2(INF, INF)


## Samples at texel centres. Repeat wrapping and linear filtering require no duplicate edge.
## Density is continuous, unthresholded and encoded in the red channel as linear UNORM8.
static func generate(seed: int = DEFAULT_SEED) -> Image:
	var base := _noise(seed, 0, 4)
	var detail := _noise(seed, 1, 2)
	var warp_x := _noise(seed, 2, 2)
	var warp_z := _noise(seed, 3, 2)
	var pixels := PackedByteArray()
	pixels.resize(RESOLUTION * RESOLUTION)
	for y in range(RESOLUTION):
		var v := (float(y) + 0.5) / RESOLUTION
		for x in range(RESOLUTION):
			var u := (float(x) + 0.5) / RESOLUTION
			var warped_u := fposmod(u + 0.13 * _periodic(warp_x, u, v, 3.0), 1.0)
			var warped_v := fposmod(v + 0.13 * _periodic(warp_z, u, v, 3.0), 1.0)
			var coarse := _periodic(base, warped_u, warped_v, 5.0)
			var fine := _periodic(detail, warped_u, warped_v, 13.0)
			var density := clampf(0.5 + 0.95 * (0.78 * coarse + 0.22 * fine), 0.0, 1.0)
			pixels[y * RESOLUTION + x] = roundi(density * 255.0)
	return Image.create_from_data(RESOLUTION, RESOLUTION, false, Image.FORMAT_R8, pixels)


## Build a larger periodic weather tile from two differently oriented
## copies of the original field. Integer transforms preserve wind wrapping.
static func atmospheric_field(source: Image) -> Image:
	if not is_instance_valid(source) or source.is_empty() or source.get_format()!=Image.FORMAT_R8: return null
	var pixels:=PackedByteArray()
	pixels.resize(RESOLUTION*RESOLUTION)
	for y in RESOLUTION:
		for x in RESOLUTION:
			var uv:=(Vector2(x,y)+Vector2.ONE*0.5)/float(RESOLUTION)
			var a:=sample_uv(source,Vector2(2.0*uv.x+uv.y,-uv.x+2.0*uv.y)+Vector2(0.17,0.31))
			var b:=sample_uv(source,Vector2(uv.x-uv.y,uv.x+uv.y)+Vector2(0.63,0.19))
			pixels[y*RESOLUTION+x]=roundi(clampf(0.5+0.90*(a-0.5)+0.45*(b-0.5),0.0,1.0)*255.0)
	return Image.create_from_data(RESOLUTION,RESOLUTION,false,Image.FORMAT_R8,pixels)


static func _noise(seed: int, stream: int, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = posmod(posmod(seed, 2147483647) + stream * 104729, 2147483647)
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.5
	noise.fractal_lacunarity = 2.0
	return noise


## Blend translated fields with a quintic envelope: value and first derivatives
## agree on opposite tile edges, including when a periodic warp crosses the seam.
static func _periodic(noise: FastNoiseLite, u: float, v: float, scale: float) -> float:
	var a := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
	var b := v * v * v * (v * (v * 6.0 - 15.0) + 10.0)
	var x := u * scale
	var y := v * scale
	var near := lerpf(noise.get_noise_2d(x, y), noise.get_noise_2d(x - scale, y), a)
	var far := lerpf(noise.get_noise_2d(x, y - scale), noise.get_noise_2d(x - scale, y - scale), a)
	# Compensate for variance lost by blending independent translated samples.
	var normalization := sqrt((a * a + (1.0 - a) * (1.0 - a)) * (b * b + (1.0 - b) * (1.0 - b)))
	return lerpf(near, far, b) / normalization


## Matches texture(sampler, uv).r with repeat_enable, filter_linear, no source_color.
## Supports any nonempty R8 image, including small fixtures. Invalid input returns zero.
static func sample_uv(image: Image, uv: Vector2) -> float:
	if not is_instance_valid(image) or image.is_empty() or image.get_format() != Image.FORMAT_R8 or not uv.is_finite():
		return 0.0
	var width := image.get_width()
	var height := image.get_height()
	var x := fposmod(float(uv.x), 1.0) * width - 0.5
	var y := fposmod(float(uv.y), 1.0) * height - 0.5
	var left := floori(x)
	var top := floori(y)
	var x0 := posmod(left, width)
	var x1 := posmod(left + 1, width)
	var y0 := posmod(top, height)
	var y1 := posmod(top + 1, height)
	var a := lerpf(image.get_pixel(x0, y0).r, image.get_pixel(x1, y0).r, x - left)
	var b := lerpf(image.get_pixel(x0, y1).r, image.get_pixel(x1, y1).r, x - left)
	return lerpf(a, b, y - top)


## UV convention: Vector2(world.x, world.z) / period_metres + phase.
## Returns wrapped coordinates; invalid inputs return INVALID_UV.
static func world_uv(world_xz: Vector2, period: float, phase: Vector2 = Vector2.ZERO) -> Vector2:
	if not world_xz.is_finite() or not phase.is_finite() or not _valid_period(period):
		return INVALID_UV
	return _wrap(float(world_xz.x) / period + phase.x, float(world_xz.y) / period + phase.y)


## A cloud pattern advected along wind uses a negative UV phase.
static func wind_phase(wind_mps: Vector2, time_seconds: float, period: float) -> Vector2:
	if not wind_mps.is_finite() or not is_finite(time_seconds) or not _valid_period(period):
		return INVALID_UV
	return _wrap(-float(wind_mps.x) * time_seconds / period, -float(wind_mps.y) * time_seconds / period)


## Ray from receiver toward the sun intersects the world-Y cloud altitude.
## The sun vector need not be normalized. Below-horizon or backwards rays are invalid.
static func project_shadow_uv(world_position: Vector3, sun_direction: Vector3, altitude: float, period: float, phase: Vector2 = Vector2.ZERO) -> Vector2:
	if not world_position.is_finite() or not sun_direction.is_finite() or not phase.is_finite() or not is_finite(altitude) or not _valid_period(period):
		return INVALID_UV
	if sun_direction.y <= 0.0 or altitude < world_position.y:
		return INVALID_UV
	var distance := (altitude - world_position.y) / float(sun_direction.y)
	var x := (world_position.x + float(sun_direction.x) * distance) / period
	var z := (world_position.z + float(sun_direction.z) * distance) / period
	return _wrap(x + phase.x, z + phase.y)


## Raw projected density, leaving threshold/opacity to the shared shader parameters.
static func sample_shadow(image: Image, world_position: Vector3, sun_direction: Vector3, altitude: float, period: float, phase: Vector2 = Vector2.ZERO) -> float:
	return sample_uv(image, project_shadow_uv(world_position, sun_direction, altitude, period, phase))


static func _valid_period(period: float) -> bool:
	return is_finite(period) and period > 0.0


static func _wrap(u: float, v: float) -> Vector2:
	if not is_finite(u) or not is_finite(v):
		return INVALID_UV
	return Vector2(fposmod(u, 1.0), fposmod(v, 1.0))
