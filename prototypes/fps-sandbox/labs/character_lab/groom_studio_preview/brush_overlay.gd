extends Control
var cursor: Vector2 = Vector2.ZERO
var brush_radius: float = 36.0
var active: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func show_brush(position_in_view: Vector2, radius: float, is_active: bool) -> void:
	cursor = position_in_view
	brush_radius = radius
	active = is_active
	show()
	queue_redraw()

func _draw() -> void:
	var color: Color = Color("#58f1ce") if active else Color(0.92,0.96,1.0,0.85)
	draw_circle(cursor,brush_radius,Color(0.3,0.9,0.8,0.065))
	draw_arc(cursor,brush_radius,0.0,TAU,64,color,1.5,true)
	draw_line(cursor-Vector2(4,0),cursor+Vector2(4,0),color,1.0,true)
	draw_line(cursor-Vector2(0,4),cursor+Vector2(0,4),color,1.0,true)
