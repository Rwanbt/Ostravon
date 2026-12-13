extends RefCounted
## A bounded clock and rain envelope shared by the native and continuous
## terrain materials. Phase can be frozen or restored for exact A/B reviews.
const PERIOD:=64.0
const DECAY:=0.24
var phase:=0.0
var rate:=0.0
var _target:=0.0
var _animated:=true
var _enabled:=false

func configure(enabled:bool,animated:bool,target:float,phase_seconds:float,restore_phase:bool)->void:
	_enabled=enabled
	_animated=animated
	_target=clampf(target,0.0,1.0) if enabled else 0.0
	if restore_phase: phase=fposmod(phase_seconds,PERIOD)
	if restore_phase or not animated or not enabled: rate=_target

func tick(delta:float)->bool:
	if not _enabled or not _animated or not is_finite(delta) or delta<=0.0: return false
	if rate==0.0 and _target==0.0: return false
	phase=fposmod(phase+delta,PERIOD)
	rate=lerpf(rate,_target,1.0-exp(-delta/DECAY))
	if absf(rate-_target)<0.001: rate=_target
	return true
