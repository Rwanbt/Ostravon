extends "res://labs/construction_lab/construction_lab.gd"

## P0.1.5 experimental lab scene. Inherits the P0.1.4 lab controls and only
## swaps the catalog (axis-2m proposal) and the prebuilt comparison recipe.

const RecipeP015 = preload("res://labs/construction_lab/construction_recipe_p015.gd")


func _populate_recipe() -> void:
	RecipeP015.build(_world)
