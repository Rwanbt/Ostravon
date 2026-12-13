extends RefCounted
## Opt-in comparison of indirect lighting on the caller's existing Environment.
## The caller owns the environment and must restore before replacing it.
## Desktop capability is supplied by the caller; live non-Forward+ is rejected.

enum Mode { OFF, SSR, SDFGI, COMBINED }

# Four camera-relative cascades trade small indoor detail for outdoor reach.
# These are conservative starting values for visual/performance comparison.
const GI_PROFILE := {
	&"sdfgi_cascades": 4,
	&"sdfgi_min_cell_size": 0.5,
	&"sdfgi_use_occlusion": true,
	&"sdfgi_read_sky_light": true,
	&"sdfgi_bounce_feedback": 0.2,
	&"sdfgi_energy": 0.55,
}
const SSR_PROFILE := {
	&"ssr_max_steps": 48,
	&"ssr_depth_tolerance": 0.15,
	&"ssr_fade_in": 0.15,
	&"ssr_fade_out": 2.0,
}

var _environment: Environment
var _baseline: Dictionary = {}
var _mode: int = Mode.OFF

func active_mode() -> int:
	return _mode

## OFF restores the baseline rather than forcing both effects off if the
## caller originally had one enabled. Invalid requests leave state untouched.
func apply(env: Environment, mode: int, desktop: bool = true) -> bool:
	if env == null or mode < Mode.OFF or mode > Mode.COMBINED:
		return false
	if _environment != null and env != _environment:
		return false
	if mode == Mode.OFF:
		return restore()
	if not desktop:
		return false
	# Headless has no actual renderer and can exercise the resource contract.
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "forward_plus":
		return false
	if _environment == null:
		_capture(env)
	if mode == _mode:
		return true
	var use_ssr := mode == Mode.SSR or mode == Mode.COMBINED
	var use_gi := mode == Mode.SDFGI or mode == Mode.COMBINED
	_configure(&"ssr_enabled", SSR_PROFILE, use_ssr)
	_configure(&"sdfgi_enabled", GI_PROFILE, use_gi)
	_mode = mode
	return true

func _capture(env: Environment) -> void:
	_environment = env
	for profile: Dictionary in [SSR_PROFILE, GI_PROFILE]:
		for key: StringName in profile:
			_baseline[key] = env.get(key)
	for key: StringName in [&"ssr_enabled", &"sdfgi_enabled"]:
		_baseline[key] = env.get(key)

func _set_if_changed(key: StringName, value: Variant) -> void:
	if _environment.get(key) != value:
		_environment.set(key, value)

func _configure(enabled_key: StringName, profile: Dictionary, enabled: bool) -> void:
	# Disable an effect before restoring its settings; an already enabled
	# effect is not toggled when switching from single to combined mode.
	if not enabled:
		_set_if_changed(enabled_key, false)
	for key: StringName in profile:
		_set_if_changed(key, profile[key] if enabled else _baseline[key])
	if enabled:
		_set_if_changed(enabled_key, true)

func restore() -> bool:
	if _environment == null:
		return true
	for key: StringName in [&"ssr_enabled", &"sdfgi_enabled"]:
		if not bool(_baseline[key]):
			_set_if_changed(key, false)
	for profile: Dictionary in [SSR_PROFILE, GI_PROFILE]:
		for key: StringName in profile:
			_set_if_changed(key, _baseline[key])
	for key: StringName in [&"ssr_enabled", &"sdfgi_enabled"]:
		_set_if_changed(key, _baseline[key])
	_environment = null
	_baseline.clear()
	_mode = Mode.OFF
	return true
