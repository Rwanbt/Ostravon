extends "res://labs/construction_lab/construction_lab.gd"

## P0.1.6 experimental roof lab scene. Inherits the P0.1.4 controls and swaps
## the catalog (axis-2m + roof proposal) and the six-zone roof review recipe.

const RecipeP016 = preload("res://labs/construction_lab/construction_recipe_p016.gd")


func _populate_recipe() -> void:
	RecipeP016.build(_world)
