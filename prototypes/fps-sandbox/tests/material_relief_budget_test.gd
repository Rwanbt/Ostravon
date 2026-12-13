extends SceneTree
const FIELD := preload("res://labs/material_lab/relief_budget_field.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _run() -> void:
	var distances: Array[float] = [0.2,0.3,1.0,1.5]
	_expect(is_equal_approx(FIELD.budget_radius(distances,100,204),1.0),"Two slots")
	_expect(FIELD.budget_radius(distances,100,8)==0.0,"Flat-only cap")
	_expect(FIELD.budget_radius(distances,100,7)==0.0,"Reject insufficient base")
	_expect(FIELD.budget_radius(distances,100,400)==2.2,"Unconstrained radius")
	var tied: Array[float]=[1.0,1.0,1.0,1.0]
	_expect(FIELD.budget_radius(tied,100,302)==1.0,"Four-way tie does not split shared morph")
	var invalid: Array[float]=[0.0,NAN]
	_expect(FIELD.budget_radius(invalid,100,400)==0.0,"Reject nonfinite distances")
	var rng := RandomNumberGenerator.new()
	rng.seed=42
	var valid := true
	for run in 1000:
		var d: Array[float]=[]
		for i in 64:
			d.append(float(rng.randi_range(0,100))/25.0)
		var cap:=rng.randi_range(128,500000)
		var radius: float=FIELD.budget_radius(d,75720,cap)
		var total:=128
		for distance in d:
			if radius>0.0001 and distance<radius:
				total+=75718
		valid=valid and total<=cap and radius>=0.0 and radius<=2.2
	_expect(valid,"1000 deterministic randomized budget cases")
	print("Relief budget policy: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
