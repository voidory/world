class_name Inventory
extends Node
## Resource counts. Soil is earned by digging and spent by filling;
## stone (and later wood, etc.) gates building, so terrain and structures
## draw on separate budgets.

signal changed

@export var starting_amounts := {"soil": 0.0, "stone": 40.0}

var amounts := {}


func _ready() -> void:
	if amounts.is_empty():
		amounts = starting_amounts.duplicate()


func get_amount(resource: String) -> float:
	return amounts.get(resource, 0.0)


func add(resource: String, amount: float) -> void:
	if amount == 0.0:
		return
	amounts[resource] = maxf(0.0, get_amount(resource) + amount)
	changed.emit()


func can_afford(cost: Dictionary) -> bool:
	for r in cost:
		if get_amount(r) < cost[r]:
			return false
	return true


func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	for r in cost:
		amounts[r] = get_amount(r) - cost[r]
	changed.emit()
	return true


func to_data() -> Dictionary:
	return amounts.duplicate()


func from_data(data: Dictionary) -> void:
	amounts = data.duplicate()
	changed.emit()
