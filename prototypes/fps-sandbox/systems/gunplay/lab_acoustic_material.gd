class_name LabAcousticMaterial
extends RefCounted
## Authored acoustic presentation profiles, independent of friction, visual
## roughness and ballistic data. Pressure reflectivity, low-pass cutoff,
## fraction of reflected ENERGY redistributed into non-specular directions.
## Values are provisional, not measured material constants.

const PROFILES := {
	&"generic": Vector3(0.25, 3500, 0.35),
	&"concrete": Vector3(0.45, 6000, 0.35),
	&"metal": Vector3(0.55, 10000, 0.08),
	&"wood": Vector3(0.28, 3500, 0.35),
	&"glass": Vector3(0.40, 10000, 0.05),
	&"stone": Vector3(0.45, 6000, 0.60),
	&"brick": Vector3(0.40, 3500, 0.55),
	&"asphalt": Vector3(0.30, 3500, 0.55),
	&"soil": Vector3(0.15, 2200, 0.65),
	&"sand": Vector3(0.12, 1200, 0.65),
	&"ice": Vector3(0.48, 10000, 0.10),
	&"snow": Vector3(0.08, 1200, 0.65),
	&"rubber": Vector3(0.18, 2200, 0.30),
	&"plastic": Vector3(0.35, 6000, 0.20),
	&"ceramic": Vector3(0.45, 10000, 0.12),
	&"fabric": Vector3(0.10, 1200, 0.50),
	&"gravel": Vector3(0.25, 3500, 0.75),
	&"grass": Vector3(0.12, 1200, 0.65),
	&"mud": Vector3(0.12, 2200, 0.30),
	&"composite": Vector3(0.30, 3500, 0.30),
	&"wet_tile": Vector3(0.48, 10000, 0.10),
	&"water": Vector3(0.40, 6000, 0.05),
	&"target": Vector3(0.35, 6000, 0.20),
}
const CUTOFFS: Array[int] = [1200, 2200, 3500, 6000, 10000]


static func profile(surface: StringName) -> Vector3:
	return PROFILES.get(surface, PROFILES[&"generic"])


static func specular_factor(surface: StringName) -> float:
	var p := profile(surface)
	return p.x * sqrt(1.0 - p.z)


static func scattered_factor(surface: StringName, incidence_weight: float) -> float:
	var p := profile(surface)
	return p.x * sqrt(p.z * clampf(incidence_weight, 0.0, 1.0))


static func filter_bus(cutoff_hz: int) -> StringName:
	if cutoff_hz <= 0:
		return &"Gunshots"
	if cutoff_hz not in CUTOFFS:
		return &""
	return StringName("AcousticLP%d" % cutoff_hz)
