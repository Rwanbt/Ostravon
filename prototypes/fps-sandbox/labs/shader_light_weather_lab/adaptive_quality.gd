extends RefCounted
## GPU-only budget controller; no gameplay, renderer or artist-state changes.
const TARGETS=[30,60,90,120]
const WINDOW:=1.0
const MIN_SAMPLES:=15
const DOWN_WINDOWS:=2
const UP_WINDOWS:=6
const COOLDOWN:=3.0
const HIGH:=0.90
const LOW:=0.65
const KEYS=["cloud_steps","rain_quality","snow_quality","splash_quality","projection_strips"]
var enabled:=false
var target:=60
var tier:=2
var _samples:Array[float]=[]
var _elapsed:=0.0
var _cooldown:=0.0
var _high:=0
var _low:=0
var p90_ms:=0.0
var transitions:=0

func start(fps:int)->bool:
	if fps not in TARGETS: return false
	enabled=true
	target=fps
	tier=2
	transitions=0
	p90_ms=0.0
	reset_window()
	_cooldown=COOLDOWN
	return true

func reset_window()->void:
	_samples.clear()
	_elapsed=0.0
	_high=0
	_low=0

func stop()->void:
	enabled=false
	tier=2
	reset_window()
	_cooldown=0.0

## One observation per presented frame; missing timings and loss of focus
## invalidate evidence rather than count as headroom. Return new tier or -1.
func observe(delta:float,gpu_ms:float,valid:bool=true)->int:
	if not enabled: return -1
	if not valid or not is_finite(delta) or delta<=0.0 or delta>0.25 or not is_finite(gpu_ms) or gpu_ms<=0.0:
		reset_window()
		return -1
	if _cooldown>0.0:
		_cooldown=maxf(0.0,_cooldown-delta)
		return -1
	_elapsed+=delta
	_samples.append(gpu_ms)
	if _elapsed+0.000001<WINDOW: return -1
	if _samples.size()<MIN_SAMPLES:
		reset_window()
		return -1
	_samples.sort()
	p90_ms=_samples[ceili(_samples.size()*0.9)-1]
	_samples.clear()
	_elapsed=0.0
	var budget:=1000.0/target
	if p90_ms>budget*HIGH:
		_high=mini(_high+1,DOWN_WINDOWS)
		_low=0
	elif p90_ms<budget*LOW:
		_low=mini(_low+1,UP_WINDOWS)
		_high=0
	else:
		_high=0
		_low=0
	var next:=tier
	if _high>=DOWN_WINDOWS and tier>0: next-=1
	elif _low>=UP_WINDOWS and tier<2: next+=1
	if next==tier: return -1
	tier=next
	transitions+=1
	reset_window()
	_cooldown=COOLDOWN
	return tier

## Manual settings are a ceiling, including custom values. Never enable
## effects or substitute a different lighting/cloud-shape algorithm.
static func effective(manual:Dictionary,level:int)->Dictionary:
	var result:Dictionary={}
	if level<0 or level>2: return result
	for key in KEYS: result[key]=manual[key]
	if level==2: return result
	result.cloud_steps=mini(manual.cloud_steps,[8,16][level])
	result.rain_quality=mini(manual.rain_quality,[2048,8192][level])
	result.snow_quality=mini(manual.snow_quality,[2048,8192][level])
	result.splash_quality=mini(manual.splash_quality,[16,24][level])
	result.projection_strips=maxi(manual.projection_strips,[4,2][level])
	return result
