extends RefCounted
## Normalized meltwater reservoir for the local review. Units are coverage
## equivalents, not litres. Only actual simulated snow loss supplies water.
const THAW_SECONDS:=90.0
var water:=0.0
var last_balance:Dictionary={}

func seed(value:float)->void:
	water=clampf(value,0.0,1.0)
	last_balance={}

func advance(delta:float,before:float,after:float,retention:float,drain_seconds:float)->void:
	if not is_finite(delta) or delta<=0.0: return
	var loss:=maxf(0.0,before-after)
	var captured:=loss*clampf(retention,0.0,1.0)
	var tau:=maxf(drain_seconds,1.0)
	var decay:=exp(-delta/tau)
	# Exact convolution of the first-order thaw source with reservoir drainage.
	# Recover the source amplitude from the actual snow loss, not the slider.
	var thaw_decay:=exp(-delta/THAW_SECONDS)
	var denominator:=1.0/tau-1.0/THAW_SECONDS
	var incoming:=0.0
	if captured>0.0:
		var amplitude:=captured/maxf(1.0-thaw_decay,1e-12)
		if absf(denominator)<1e-8:
			incoming=amplitude*delta/THAW_SECONDS*thaw_decay
		else:
			incoming=amplitude*(thaw_decay-decay)/(THAW_SECONDS*denominator)
		incoming=clampf(incoming,0.0,captured)
	var old:=water
	var available:=old*decay+incoming
	water=clampf(available,0.0,1.0)
	last_balance={"before":old,"snow_loss":loss,"captured":captured,"drained":maxf(0.0,old+captured-available),"overflow":maxf(0.0,available-1.0),"after":water}

func ground_wetness(base:float)->float:
	return 1.0-(1.0-clampf(base,0.0,1.0))*(1.0-water)
