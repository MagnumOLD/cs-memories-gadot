extends Resource
class_name CS16BuyItemData
## Inspector-editable item data used by the buy system.

@export var id: StringName
@export var name: String
@export var price: int = 0
@export var category: StringName
@export var teams: Array[int] = [1, 2]
@export var kind: StringName


func to_dictionary() -> Dictionary:
	return {
		"name": name,
		"price": price,
		"category": String(category),
		"teams": teams.duplicate(),
		"kind": String(kind)
	}
