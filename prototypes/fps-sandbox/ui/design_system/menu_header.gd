extends Control
## Shared non-interactive header. Traces are clipped only by the header edge.

const COMPACT_WIDTH := 620.0

@export var brand_text := "OSTRAVON"
@export var context_text := "FPS SANDBOX"


func _ready() -> void:
	$Brand.text = brand_text
	$Context.text = context_text
	resized.connect(_update_layout)
	_update_layout()


func _update_layout() -> void:
	$Context.visible = size.x >= COMPACT_WIDTH
	$CopperTraces.modulate.a = 0.64 if size.x >= COMPACT_WIDTH else 0.35
