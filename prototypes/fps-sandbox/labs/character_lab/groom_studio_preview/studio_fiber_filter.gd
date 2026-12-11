extends RefCounted
## Preview-only sampling quality. Preserve all prior viewport settings on exit.
## No geometry widening, alpha transparency or document mutation.
const REFERENCE: int = 0
const SPATIAL_150: int = 1
const SPATIAL_200: int = 2
const TEMPORAL: int = 3
var _viewport: Viewport
var _previous: Dictionary = {}
var mode: int = REFERENCE

static func supported(value: int, renderer: String) -> bool:
	if value==REFERENCE:
		return true
	if value in [SPATIAL_150,SPATIAL_200]:
		return renderer in ["forward_plus","mobile"]
	return value==TEMPORAL and renderer=="forward_plus"

func enable(viewport: Viewport, value: int, renderer: String) -> bool:
	if not is_instance_valid(viewport) or not supported(value,renderer):
		return false
	if _viewport!=viewport:
		restore()
		_viewport = viewport
		_previous = {"msaa":viewport.msaa_3d,"scale":viewport.scaling_3d_scale,
			"scaling_mode":viewport.scaling_3d_mode,"taa":viewport.use_taa,"screen_aa":viewport.screen_space_aa}
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 1.5 if value==SPATIAL_150 else (2.0 if value==SPATIAL_200 else 1.0)
	viewport.use_taa = value==TEMPORAL
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	mode = value
	return true

func restore() -> void:
	if is_instance_valid(_viewport) and not _previous.is_empty():
		_viewport.msaa_3d = _previous.msaa
		_viewport.scaling_3d_mode = _previous.scaling_mode
		_viewport.scaling_3d_scale = _previous.scale
		_viewport.use_taa = _previous.taa
		_viewport.screen_space_aa = _previous.screen_aa
	_viewport = null
	_previous.clear()
	mode = REFERENCE
