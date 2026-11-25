class_name BuildingCatalog
extends RefCounted
## The recipes the build board offers, in board order. Later buildings call
## `town.catalog.register(...)` to add a control without touching the board.

signal changed()

var recipes: Array[BuildingRecipe] = []


## Replaces a recipe with the same id, so a later issue can retune one in place.
func register(recipe: BuildingRecipe) -> void:
	if recipe == null:
		return
	for index: int in recipes.size():
		if recipes[index].id == recipe.id:
			recipes[index] = recipe
			changed.emit()
			return
	recipes.append(recipe)
	changed.emit()


func find(recipe_id: StringName) -> BuildingRecipe:
	for recipe: BuildingRecipe in recipes:
		if recipe.id == recipe_id:
			return recipe
	return null
