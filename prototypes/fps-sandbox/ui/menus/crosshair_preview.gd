extends Control

const Renderer = preload("res://ui/crosshair_renderer.gd")

enum Mode { RANGED, MELEE, REFLEX, SCOPE }

const BASE_SPREAD := 8.0
const MOTION_AMPLITUDE := Vector2(30, 12)
const BACKGROUNDS := [Color("191e21"), Color("394346"), Color("5e6962")]

var _profile: Dictionary = {}
var _mode := Mode.RANGED
var _moving := false
var _melee_in_range := false
var _phase := 0.0
var _burst := 0.0
var _hitmarker_kind := ""
var _hitmarker_duration := 0.0
var _hitmarker_remaining := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visibility_changed.connect(_update_processing)
	_update_processing()


func set_profile(profile: Dictionary) -> void:
	_profile = profile
	queue_redraw()


func set_mode(index: int) -> void:
	_mode = index as Mode
	queue_redraw()


func set_melee_in_range(enabled: bool) -> void:
	_melee_in_range = enabled
	queue_redraw()


func set_motion(enabled: bool) -> void:
	_moving = enabled
	_update_processing()
	queue_redraw()


func simulate_shot() -> void:
	_burst = 1.0
	_update_processing()
	queue_redraw()


func simulate_hitmarker(kind: String) -> void:
	var markers: Dictionary = _profile.get("hitmarkers", {})
	var marker: Dictionary = markers.get(kind, {})
	_hitmarker_kind = kind
	_hitmarker_duration = float(marker.get("duration", 0.0))
	_hitmarker_remaining = _hitmarker_duration if marker.get("enabled", false) else 0.0
	_update_processing()
	queue_redraw()


func stop_hitmarker() -> void:
	_hitmarker_remaining = 0.0
	_update_processing()
	queue_redraw()


func _update_processing() -> void:
	set_process(is_visible_in_tree() and (_moving or _burst > 0.0 or _hitmarker_remaining > 0.0))


func _process(delta: float) -> void:
	if _moving:
		_phase = fposmod(_phase + delta * 3.0, TAU)
	_burst = move_toward(_burst, 0.0, delta * 1.8)
	_hitmarker_remaining = maxf(0.0, _hitmarker_remaining - delta)
	_update_processing()
	queue_redraw()


func _draw() -> void:
	var strip_width := size.x / BACKGROUNDS.size()
	for index in BACKGROUNDS.size():
		draw_rect(Rect2(strip_width * index, 0, strip_width, size.y), BACKGROUNDS[index])
	if _profile.is_empty():
		return
	# The renderer sizes everything from the screen it draws on. Passing the game
	# screen keeps the preview faithful: reticles at their in-game pixel size,
	# the scope as a scaled-down picture of the whole screen.
	var screen := game_screen_size()
	var steady := screen * 0.5
	var aim := steady
	if _moving:
		aim += Vector2(sin(_phase), sin(_phase * 2.0)) * MOTION_AMPLITUDE
	var spread := BASE_SPREAD + _burst * 28.0
	if _mode == Mode.SCOPE:
		var fit := minf(size.x / screen.x, size.y / screen.y)
		draw_set_transform((size - screen * fit) * 0.5, 0.0, Vector2.ONE * fit)
		Renderer.draw_scope(self, screen, 1.0, _profile)
	else:
		draw_set_transform((size - screen) * 0.5)
		if _mode == Mode.REFLEX:
			Renderer.draw_reflex(self, screen, 1.0, _profile)
		else:
			Renderer.draw_reticle(self, screen, aim, spread, 1.0, _profile, _mode == Mode.MELEE, steady, _melee_in_range)
	if _hitmarker_remaining > 0.0:
		var alpha := Renderer.hitmarker_alpha(_hitmarker_remaining, _hitmarker_duration)
		Renderer.draw_hitmarker(self, screen, aim, alpha, _hitmarker_kind, _profile)
	draw_set_transform(Vector2.ZERO)


## Size of the screen the HUD reticle is drawn on, the same rect GunplaySpreadReticle uses.
func game_screen_size() -> Vector2:
	return get_tree().root.get_visible_rect().size
