extends RefCounted
## Neutral anatomical region, independent of morphs and authored hair.
## Smooth anterior/temporal band inside the existing conservative mask.
const Mask = preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const IRREGULARITY_AMPLITUDE: float = 0.45

static func weight(point: Vector3, margin: float) -> float:
	if not point.is_finite() or not is_finite(margin) or margin<0.0:
		return 0.0
	var azimuth: float = rad_to_deg(atan2(absf(point.x),point.z-Mask.CENTER_Z))
	var anterior: float = 1.0-smoothstep(65.0,115.0,azimuth)
	var band: float = 1.0-smoothstep(0.012,0.040,margin)
	return anterior*band

## Broad frontal interior in neutral body space; no authored part or shape.
static func front_weight(point: Vector3, margin: float) -> float:
	if not point.is_finite() or not is_finite(margin) or margin<=0.0:
		return 0.0
	var azimuth: float = rad_to_deg(atan2(absf(point.x),point.z-Mask.CENTER_Z))
	var anterior: float = 1.0-smoothstep(45.0,100.0,azimuth)
	var interior: float = smoothstep(0.006,0.018,margin)
	# Near the crown, azimuth becomes ill-conditioned; leave its density closer
	# to the baseline rather than selecting a narrow wedge through the pole.
	var upper: float = 1.0-smoothstep(1.650,1.675,point.y)
	return anterior*interior*upper

## Target the anterior 7–18mm mask-margin band, not the deep interior.
static func front_band_weight(point: Vector3, margin: float) -> float:
	if not point.is_finite() or not is_finite(margin) or margin<=0.003 or margin>=0.028:
		return 0.0
	var azimuth: float = rad_to_deg(atan2(absf(point.x),point.z-Mask.CENTER_Z))
	var anterior: float = 1.0-smoothstep(45.0,100.0,azimuth)
	var upper: float = 1.0-smoothstep(1.650,1.675,point.y)
	return anterior*upper*smoothstep(0.003,0.007,margin)*(1.0-smoothstep(0.018,0.028,margin))

## Signed, continuous neutral-space modulation. Two nonharmonic angular
## wavelengths (roughly 13 and 6 mm on the frontal scalp) avoid identical
## adjacent clusters. No RNG, root IDs, or change to the anatomical mask.
static func irregularity_field(point: Vector3, margin: float) -> float:
	if not point.is_finite() or not is_finite(margin) or margin<=0.0 or margin>=0.010:
		return 0.0
	var angle: float = atan2(point.x,point.z-Mask.CENTER_Z)
	var anterior: float = 1.0-smoothstep(45.0,95.0,absf(rad_to_deg(angle)))
	if anterior<=0.0:
		return 0.0
	var envelope: float = smoothstep(0.0,0.0015,margin)*(1.0-smoothstep(0.004,0.010,margin))
	var wave: float = 0.62*sin(36.0*angle+0.65)+0.38*sin(83.0*angle+1.8+0.55*sin(11.0*angle))
	return anterior*envelope*wave

static func density(point: Vector3, margin: float, bias: float, transition_m: float, front_volume: float = 0.0, front_band_bias: float = 0.0, hairline_irregularity: float = 0.0) -> float:
	# Bounded redistribution: the total sample count stays fixed, no roots
	# outside the mask. Keep a smooth fade at the very edge.
	if margin<=0.0:
		return 0.0
	var edge: float = smoothstep(0.0,transition_m,margin)
	var band: float = weight(point,margin)
	var legacy: float = lerpf(1.0-bias*0.68,1.0,band)
	if front_volume==0.0 and front_band_bias==0.0 and hairline_irregularity==0.0:
		return edge*legacy
	# Fixed budget: prefer frontal interior while retaining a nonzero posterior
	# probability. Existing hairline protection is retained when bias is enabled.
	var broad: float = maxf(band*bias,front_weight(point,margin))
	var floor: float = 1.0-maxf(bias*0.68,0.60)
	var base: float = lerpf(legacy,lerpf(floor,1.0,broad),front_volume)
	var probability: float = edge*base
	# Normalize the acceptance weight globally: a 2.25x relative peak
	# cannot be obtained by clipping already saturated legacy probabilities.
	# Fixed sample budget redistributes rather than adding roots.
	var boost: float = 1.25*front_band_bias
	if front_band_bias!=0.0:
		probability = edge*base*(1.0+boost*front_band_weight(point,margin))/(1.0+boost)
	if hairline_irregularity==0.0:
		return probability
	var amplitude: float = IRREGULARITY_AMPLITUDE*hairline_irregularity
	return probability*(1.0+amplitude*irregularity_field(point,margin))/(1.0+amplitude)
