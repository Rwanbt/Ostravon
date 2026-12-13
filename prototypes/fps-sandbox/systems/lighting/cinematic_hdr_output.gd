extends RefCounted
## Window-local HDR output request. Internal HDR lighting is independent.
## The engine handles display hotplug and SDR fallback; do not alter scene energy.
var _window:Window
var _original_request:=false
var _original_hdr_2d:=false

func apply(window:Window,desktop:bool)->bool:
	if is_instance_valid(_window) or not is_instance_valid(window) or not desktop: return false
	if DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method() not in ["forward_plus","mobile"]: return false
	_window=window
	_original_request=window.hdr_output_requested
	_original_hdr_2d=window.use_hdr_2d
	window.hdr_output_requested=true
	return true

func active()->bool:
	return is_instance_valid(_window)

static func capabilities(window:Window)->Dictionary:
	if not is_instance_valid(window): return {}
	var id:=window.get_window_id()
	return {"display_driver":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"requested":window.hdr_output_requested,"supported":DisplayServer.window_is_hdr_output_supported(id),
		"enabled":DisplayServer.window_is_hdr_output_enabled(id),"output_max_linear":window.get_output_max_linear_value(),
		"hdr_2d":window.use_hdr_2d}

func restore()->void:
	if active():
		_window.hdr_output_requested=_original_request
		_window.use_hdr_2d=_original_hdr_2d
	_window=null
