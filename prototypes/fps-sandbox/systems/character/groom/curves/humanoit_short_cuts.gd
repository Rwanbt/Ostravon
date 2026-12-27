extends RefCounted
## Humanoit b802c2a, src/hair-studio/short-cuts.js:shortCut.
## MIT notice: ../rendering/humanoit_root_pigment.gdshaderinc.
## Use existing HM08 follicles instead of rejection sampling on a sphere.
## Local +Y is the actual surface normal, so the saved guides follow morphs.
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const NAMES := ["Rasé", "Brosse", "Raie courte", "Plaqué arrière"]
const LENGTHS := [0.015,0.030,0.065,0.090]
const FIRST_ID := 2
const KNOTS := 24

static func generate(fitted: Dictionary, ids: Array[int], cut: int, length_m: float) -> Dictionary:
	if cut<0 or cut>=NAMES.size() or not is_finite(length_m) or length_m<=0:
		return {}
	var curves := {}
	for id in ids:
		if id<0 or id>=fitted.frames.size() or curves.has(id):
			return {}
		var frame: Basis = fitted.frames[id]
		var rng := RandomNumberGenerator.new()
		rng.seed = 74231+id
		var n := frame.y
		var edge := smoothstep(-0.15,0.26,n.y-0.32*n.z)
		var spread := (0.50+0.5*edge)*(0.78+rng.randf()*0.38)
		var path := strand(n,cut,spread,rng.randf()-0.5,rng.randf()-0.5)
		var local := PackedVector3Array([Vector3.ZERO])
		for j in range(1,KNOTS):
			local.append(frame.transposed()*path[j]*(length_m/LENGTHS[cut]))
		if not Set.valid_curve(id,local):
			return {}
		curves[id] = local
	return curves

static func strand(n: Vector3, cut: int, spread: float, noise: float, twist: float) -> PackedVector3Array:
	var crown := smoothstep(0.41,0.86,n.y+0.21*n.z)
	var front := smoothstep(0.08,0.8,n.z)
	var temple := smoothstep(0.46,0.83,absf(n.x))*(1.0-smoothstep(0.15,0.63,n.y))
	var sweep := (1.0 if n.x+0.32+0.12*n.z>0 else -1.0)*crown if cut==2 else 0.0
	var wave := 0.1*sin(19*n.x+4*n.z)+(0.08+0.33*temple)*noise
	var direction := Vector3(sweep*(1.0+0.67*front)+wave,n.z-0.87*(1.0-crown),-n.y-0.29)
	var tangent := direction.slide(n).normalized()
	var lengths := [10+4*crown,13+4*crown,15+38*crown+13*front,23+54*crown+13*front]
	var lifts := [4+2*crown,5+18*crown+6*front,5+7*crown+7*front,6+6*crown+8*front]
	var turn := twist*(3.6 if cut<2 else 0.9)
	var result := PackedVector3Array()
	for j in KNOTS:
		var t := float(j)/(KNOTS-1)
		var arc: float = t*spread*lengths[cut]/100.0
		var rise: float = spread*lifts[cut]*t*(1.0+(0.27 if cut<2 else 1.8)*(1.0-t))
		var radial := (100.0+rise)*cos(arc)/1000.0-0.1
		var curl := 0.001*turn*sin(t*PI)
		result.append(n*radial+tangent*0.1*sin(arc)+Vector3(n.z,0,-n.x)*curl)
	return result
