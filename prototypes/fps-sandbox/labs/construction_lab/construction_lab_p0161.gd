extends "res://labs/construction_lab/construction_lab.gd"

## P0.1.6.1 roof review lab scene. Inherits P0.1.4 controls and radial menu;
## swaps the catalog to the v3 roof contract and builds the nine-zone gallery
## through the placement solver.

const RecipeP0161 = preload("res://labs/construction_lab/construction_recipe_p0161.gd")


func _populate_recipe() -> void:
	var result: Dictionary = RecipeP0161.build(_world)
	var failures: Array = result.get("failures", [])
	if not failures.is_empty():
		push_warning("P0.1.6.1 recipe placement refusals: %d" % failures.size())
