extends RefCounted
## Screen-space local bounce for the caller's existing cinematic environment.
## Restore the previous indirect controller before applying this profile.
## The caller must restore before replacing the environment.

const Indirect = preload("res://systems/lighting/cinematic_indirect.gd")
const SSIL_PROFILE := {
	&"ssil_radius": 2.0,
	&"ssil_intensity": 0.35,
	&"ssil_sharpness": 0.85,
	&"ssil_normal_rejection": 1.0,
}

var _environment: Environment
var _baseline: Dictionary = {}

func active() -> bool:
	return _environment != null

## SSIL augments local visible bounce without enabling SDFGI or replacing
## ambient settings. SSR uses the same parameters as the indirect comparison.
func apply(env: Environment, with_ssr: bool = false, desktop: bool = true) -> bool:
	if env == null or not desktop or env.sdfgi_enabled:
		return false
	if active() and env != _environment:
		return false
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "forward_plus":
		return false
	if not active():
		_capture(env)
	_configure(&"ssil_enabled", SSIL_PROFILE, true)
	_configure(&"ssr_enabled", Indirect.SSR_PROFILE, with_ssr)
	return true

func _capture(env: Environment) -> void:
	_environment = env
	for profile: Dictionary in [SSIL_PROFILE, Indirect.SSR_PROFILE]:
		for key: StringName in profile:
			_baseline[key] = env.get(key)
	for key: StringName in [&"ssil_enabled", &"ssr_enabled"]:
		_baseline[key] = env.get(key)

func _set_if_changed(key: StringName, value: Variant) -> void:
	if _environment.get(key) != value:
		_environment.set(key, value)

func _configure(enabled_key: StringName, profile: Dictionary, enabled: bool) -> void:
	if not enabled:
		_set_if_changed(enabled_key, false)
	for key: StringName in profile:
		_set_if_changed(key, profile[key] if enabled else _baseline[key])
	if enabled:
		_set_if_changed(enabled_key, true)

func restore() -> bool:
	if not active():
		return true
	for key: StringName in [&"ssil_enabled", &"ssr_enabled"]:
		if not bool(_baseline[key]):
			_set_if_changed(key, false)
	for profile: Dictionary in [SSIL_PROFILE, Indirect.SSR_PROFILE]:
		for key: StringName in profile:
			_set_if_changed(key, _baseline[key])
	for key: StringName in [&"ssil_enabled", &"ssr_enabled"]:
		_set_if_changed(key, _baseline[key])
	_environment = null
	_baseline.clear()
	return true
