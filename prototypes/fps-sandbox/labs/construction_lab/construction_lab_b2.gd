extends "res://labs/construction_lab/construction_lab.gd"

## Isolated P0.1.5/B.2 pilot kit lab scene. Inherits the P0.1.5 placement
## system, FPS integration, radial menu and F3 diagnostics unchanged; only the
## profile file (V2 + B.2 model variants) and the prebuilt recipe change.

const RecipeB2 = preload("res://labs/construction_lab/construction_recipe_b2.gd")


func _populate_recipe() -> void:
	RecipeB2.build(_world)
