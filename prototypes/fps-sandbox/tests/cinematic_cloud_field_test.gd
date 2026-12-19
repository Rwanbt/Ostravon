extends SceneTree

const FIELD := preload("res://systems/lighting/cinematic_cloud_field.gd")
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, label: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.00001


func _run() -> void:
	var begin := Time.get_ticks_msec()
	var image := FIELD.generate()
	print("Generation: %d ms" % (Time.get_ticks_msec() - begin))
	_expect(image.get_size() == Vector2i(512, 512) and image.get_format() == Image.FORMAT_R8 and not image.has_mipmaps(), "512 squared linear R8, no mips")
	var bytes := image.get_data()
	_expect(bytes.size() == 512 * 512, "One byte per texel")
	_expect(FIELD.generate().get_data() == bytes, "Identical seed yields byte-identical data")
	_expect(FIELD.generate(FIELD.DEFAULT_SEED + 1).get_data() != bytes, "Distinct seed varies density")
	_test_distribution(bytes)
	_test_sampler()
	_test_projection(image)
	var weather:=FIELD.atmospheric_field(image)
	_expect(weather!=null and weather.get_size()==image.get_size() and weather.get_format()==Image.FORMAT_R8,"Atmospheric tile bounded to one R8 texture")
	_expect(weather.get_data()!=bytes and weather.get_data()==FIELD.atmospheric_field(image).get_data(),"Distinct deterministic weather tile")
	var seam:=0.0
	var quarter_repeat:=0.0
	for y in range(0,512,8):
		var uv:=Vector2(0.13,float(y)/512.0)
		seam=maxf(seam,absf(FIELD.sample_uv(weather,uv)-FIELD.sample_uv(weather,uv+Vector2.ONE)))
		quarter_repeat+=absf(FIELD.sample_uv(weather,uv)-FIELD.sample_uv(weather,uv+Vector2(1.0/6.0,0.0)))
	_expect(seam<0.00001 and quarter_repeat/64.0>0.04,"Periodic seam and no repeat at the old 1600m scale")
	_expect(FIELD.atmospheric_field(null)==null,"Invalid atmospheric input rejected")
	print("Cinematic cloud field: %d passed, %d failed." % [checks - failed, failed])
	quit(0 if failed == 0 else 1)


func _test_distribution(bytes: PackedByteArray) -> void:
	var histogram := PackedInt32Array()
	histogram.resize(256)
	var total := 0.0
	var sum_square := 0.0
	var seam_delta := 0.0
	var interior_delta := 0.0
	var seam_max := 0
	for y in range(512):
		for x in range(512):
			var value := int(bytes[y * 512 + x])
			histogram[value] += 1
			total += value
			sum_square += value * value
			if x < 511:
				interior_delta += absi(value - int(bytes[y * 512 + x + 1]))
			if y < 511:
				interior_delta += absi(value - int(bytes[(y + 1) * 512 + x]))
		var dx := absi(int(bytes[y * 512]) - int(bytes[y * 512 + 511]))
		var dy := absi(int(bytes[y]) - int(bytes[511 * 512 + y]))
		seam_delta += dx + dy
		seam_max = maxi(seam_max, maxi(dx, dy))
	var mean := total / bytes.size()
	var deviation := sqrt(sum_square / bytes.size() - mean * mean)
	var levels := 0
	for count in histogram:
		levels += int(count > 0)
	seam_delta /= 1024.0
	interior_delta /= (2.0 * 512.0 * 511.0)
	print("Density mean=%.3f stddev=%.3f levels=%d seam_mean=%.3f interior_mean=%.3f seam_max=%d endpoint_fraction=%.5f" % [mean / 255.0, deviation / 255.0, levels, seam_delta, interior_delta, seam_max, float(histogram[0] + histogram[255]) / bytes.size()])
	_expect(mean > 85.0 and mean < 170.0 and deviation > 15.0 and deviation < 75.0, "Cloud field has useful continuous contrast")
	_expect(levels > 120 and float(histogram[0] + histogram[255]) / bytes.size() < 0.05, "Unthresholded density with limited saturation")
	_expect(seam_delta < maxf(2.0, 2.0 * interior_delta) and seam_max < 24, "Opposite edges match ordinary adjacent texels")
	_expect(interior_delta < 8.0, "Spatially coherent density rather than independent noise")


func _test_sampler() -> void:
	var image := Image.create_from_data(2, 2, false, Image.FORMAT_R8, PackedByteArray([0, 64, 128, 255]))
	_expect(_near(FIELD.sample_uv(image, Vector2(0.25, 0.25)), 0.0), "First texel centre")
	_expect(_near(FIELD.sample_uv(image, Vector2(0.75, 0.25)), 64.0 / 255.0), "Right texel centre")
	_expect(_near(FIELD.sample_uv(image, Vector2(0.25, 0.75)), 128.0 / 255.0), "Bottom texel centre")
	_expect(_near(FIELD.sample_uv(image, Vector2(0.5, 0.5)), 447.0 / 1020.0), "Bilinear four-texel average")
	_expect(_near(FIELD.sample_uv(image, Vector2.ZERO), 447.0 / 1020.0), "Bilinear across both repeat seams")
	_expect(_near(FIELD.sample_uv(image, Vector2(-0.25, 1.75)), 1.0), "Negative and positive UV repeat")
	_expect(_near(FIELD.sample_uv(image, Vector2(0.0, 0.25)), 32.0 / 255.0), "Bilinear across horizontal seam")
	_expect(_near(FIELD.sample_uv(image, Vector2(0.2, 0.3)), FIELD.sample_uv(image, Vector2(3.2, -1.7))), "Integer UV shifts preserve sample")
	_expect(FIELD.sample_uv(null, Vector2.ZERO) == 0.0 and FIELD.sample_uv(Image.new(), Vector2.ZERO) == 0.0, "Absent images rejected")
	_expect(FIELD.sample_uv(Image.create_empty(2, 2, false, Image.FORMAT_RGBA8), Vector2.ZERO) == 0.0, "Wrong image format rejected")
	_expect(FIELD.sample_uv(image, Vector2(NAN, 0.0)) == 0.0, "Nonfinite UV rejected")


func _test_projection(image: Image) -> void:
	var uv := FIELD.world_uv(Vector2(-250.0, 500.0), 1000.0, Vector2(0.1, 0.2))
	_expect(uv.is_equal_approx(Vector2(0.85, 0.7)), "World XZ convention with wrap and phase")
	var phase := FIELD.wind_phase(Vector2(10.0, -5.0), 20.0, 1000.0)
	_expect(phase.is_equal_approx(Vector2(0.8, 0.1)), "Wind phase uses negative displacement")
	_expect(FIELD.world_uv(Vector2(200.0, -100.0), 1000.0, phase).is_equal_approx(Vector2.ZERO), "Pattern advects along wind")
	var position := Vector3(100.0, 20.0, -200.0)
	var sun := Vector3(1.0, 2.0, -3.0)
	var expected := FIELD.world_uv(Vector2(150.0, -350.0), 1000.0, phase)
	var projected := FIELD.project_shadow_uv(position, sun, 120.0, 1000.0, phase)
	_expect(projected.is_equal_approx(expected), "Oblique solar ray intersects cloud plane")
	_expect(projected.is_equal_approx(FIELD.project_shadow_uv(position, sun * 4.0, 120.0, 1000.0, phase)), "Sun vector scale invariant")
	_expect(_near(FIELD.sample_shadow(image, position, sun, 120.0, 1000.0, phase), FIELD.sample_uv(image, expected)), "Sky plane and projected shadow sample same field")
	_expect(FIELD.project_shadow_uv(position, Vector3.UP, 120.0, 1000.0).is_equal_approx(FIELD.world_uv(Vector2(position.x, position.z), 1000.0)), "Vertical sun gives no XZ shift")
	_expect(not FIELD.project_shadow_uv(position, Vector3.DOWN, 120.0, 1000.0).is_finite(), "Below-horizon sun rejected")
	_expect(not FIELD.project_shadow_uv(position, Vector3.RIGHT, 120.0, 1000.0).is_finite(), "Horizon ray rejected")
	_expect(not FIELD.project_shadow_uv(position, sun, 10.0, 1000.0).is_finite(), "Cloud plane below receiver rejected")
	_expect(not FIELD.world_uv(Vector2.ZERO, 0.0).is_finite() and not FIELD.world_uv(Vector2.ZERO, INF).is_finite(), "Invalid period rejected")
	_expect(not FIELD.wind_phase(Vector2.ONE, INF, 1000.0).is_finite(), "Invalid time rejected")
	_expect(not FIELD.project_shadow_uv(position, Vector3(NAN, 1.0, 0.0), 120.0, 1000.0).is_finite(), "Invalid sun rejected")
	_expect(FIELD.sample_shadow(image, position, Vector3.DOWN, 120.0, 1000.0) == 0.0, "Invalid projection gives zero raw density")
