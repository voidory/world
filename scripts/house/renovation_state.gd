class_name RenovationState
extends RefCounted
## A renovation in progress: the house, what has been spent on it, and every
## change the player makes, each checked against the house's rules and
## costed from the building catalogue. Each change can be undone.
##
## Every method that changes the house returns "" on success or the reason
## it can't be done.

signal changed

var house: HouseData
var kit: Dictionary
var budget := 0.0
var spent := 0.0
## What each change cost, newest last: {"what": String, "cost": float}.
var ledger: Array[Dictionary] = []
## Spent from the same purse on furniture (kept by the furnishing rooms).
var furniture_spent := 0.0
var _undo: Array = []


func _init(h: HouseData, budget_guilders := 0.0) -> void:
	house = h
	kit = h.kit
	budget = budget_guilders


func remaining() -> float:
	return budget - spent - furniture_spent


func costs() -> Dictionary:
	return kit.get("costs", {})


func _snapshot() -> void:
	_undo.append({"house": house.to_dict().duplicate(true), "spent": spent, "ledger": ledger.size()})
	if _undo.size() > 60:
		_undo.pop_front()


func can_undo() -> bool:
	return not _undo.is_empty()


func undo() -> void:
	if _undo.is_empty():
		return
	var snap: Dictionary = _undo.pop_back()
	house.apply_dict(snap["house"])
	spent = float(snap["spent"])
	ledger.resize(int(snap["ledger"]))
	changed.emit()


func _charge(what: String, cost: float) -> void:
	spent += cost
	ledger.append({"what": what, "cost": cost})


func _afford(cost: float) -> String:
	if budget > 0.0 and spent + furniture_spent + cost > budget + 0.001:
		return "That would cost %s and you have %s left." % [money(cost), money(remaining())]
	return ""


static func money(v: float) -> String:
	if absf(v - roundf(v)) < 0.05:
		return "ƒ %d" % roundi(v)
	return "ƒ %.1f" % v


# ---------------------------------------------------------------------------
# Walls


func wall_cost(a: Vector2i, b: Vector2i, kind: String) -> float:
	var m := (b - a).length() * HouseData.CELL
	return m * float(costs().get("wall_brick_m" if kind == "brick" else "wall_timber_m", 3))


## Build a partition between two grid points on one line.
func build_wall(s: int, a: Vector2i, b: Vector2i, kind := "timber") -> String:
	if a.x != b.x and a.y != b.y:
		return "Walls run straight along the grid."
	var cost := wall_cost(a, b, kind)
	var no := _afford(cost)
	if no != "":
		return no
	_snapshot()
	if not house.add_wall(s, a, b, kind):
		_undo.pop_back()
		return "A wall can't go there."
	_charge("%s wall, %.2f m" % ["Brick" if kind == "brick" else "Timber", (b - a).length() * HouseData.CELL], cost)
	changed.emit()
	return ""


## Take down the partitions between two grid points.
func demolish_wall(s: int, a: Vector2i, b: Vector2i) -> String:
	if a.x != b.x and a.y != b.y:
		return "Walls run straight along the grid."
	var probe := HouseData.from_dict(house.to_dict().duplicate(true), kit)
	var m := probe.remove_wall(s, a, b)
	if m <= 0.0:
		return "There's no wall there to take down."
	var cost := m * float(costs().get("wall_remove_m", 1))
	var no := _afford(cost)
	if no != "":
		return no
	_snapshot()
	house.remove_wall(s, a, b)
	_charge("Wall taken down, %.2f m" % m, cost)
	changed.emit()
	return ""


# ---------------------------------------------------------------------------
# Openings


func place_opening(o: Dictionary) -> String:
	var why := house.opening_problem(o)
	if why != "":
		return why
	var t := house.opening_type(o)
	var cost := float(t.get("price", 5))
	var no := _afford(cost)
	if no != "":
		return no
	_snapshot()
	house.openings.append(o)
	_charge(t.get("en", "Opening"), cost)
	changed.emit()
	return ""


func remove_opening(i: int) -> String:
	if i < 0 or i >= house.openings.size():
		return "Nothing to take out."
	var cost := float(costs().get("opening_remove", 2))
	var no := _afford(cost)
	if no != "":
		return no
	_snapshot()
	var t := house.opening_type(house.openings[i])
	house.openings.remove_at(i)
	_charge("%s taken out" % t.get("en", "Opening"), cost)
	changed.emit()
	return ""


## Put a different kind of opening in the same place (new windows in old
## frames' places): the new one's price, no removal cost.
func swap_opening(i: int, type: String) -> String:
	if i < 0 or i >= house.openings.size():
		return "Nothing to replace."
	var o: Dictionary = house.openings[i].duplicate()
	o["type"] = type
	var old: Dictionary = house.openings[i]
	house.openings.remove_at(i)
	var why := house.opening_problem(o)
	house.openings.insert(i, old)
	if why != "":
		return why
	var t := house.opening_type(o)
	var cost := float(t.get("price", 5))
	var no := _afford(cost)
	if no != "":
		return no
	_snapshot()
	house.openings[i] = o
	_charge(t.get("en", "Opening"), cost)
	changed.emit()
	return ""


# ---------------------------------------------------------------------------
# Finishes and uses


func room_at(s: int, c: Vector2i) -> Dictionary:
	var rooms := house.rooms(s)
	var i := HouseData.room_of(rooms, c)
	return rooms[i] if i >= 0 else {}


## Wall area of a room (perimeter times height, openings not deducted:
## close enough for an estimate).
func wall_area(rm: Dictionary) -> float:
	var cells_set := {}
	for c in rm["cells"]:
		cells_set[c] = true
	var edges := 0
	for c in rm["cells"]:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not cells_set.has(c + d):
				edges += 1
	return edges * HouseData.CELL * minf(house.height_of(int(rm["s"])), 3.0)


func finish_cost(rm: Dictionary, key: String, finish: String) -> float:
	var f: Dictionary = kit.get("finishes", {}).get(key, {}).get(finish, {})
	var area: float = rm["area"] if key == "floor" else wall_area(rm)
	return area * float(f.get("price_m2", 1.0))


## Lay a floor or finish the walls of the room around cell c.
func finish_room(s: int, c: Vector2i, key: String, finish: String) -> String:
	if not kit.get("finishes", {}).get(key, {}).has(finish):
		return "Unknown finish."
	var rm := room_at(s, c)
	if rm.is_empty():
		return "No room there."
	if rm.get(key, "") == finish:
		return "It's already finished that way."
	var cost := finish_cost(rm, key, finish)
	var no := _afford(cost)
	if no != "":
		return no
	_snapshot()
	for cell in rm["cells"]:
		house.set_cell(s, cell, key, finish)
	var f: Dictionary = kit["finishes"][key][finish]
	_charge("%s, %.0f m²" % [f.get("en", finish), rm["area"] if key == "floor" else wall_area(rm)], cost)
	changed.emit()
	return ""


## Say what a room is for (free: it's a decision, not work).
func set_use(s: int, c: Vector2i, use: String) -> String:
	if not kit.get("uses", {}).has(use):
		return "Unknown use."
	var rm := room_at(s, c)
	if rm.is_empty():
		return "No room there."
	_snapshot()
	for cell in rm["cells"]:
		house.set_cell(s, cell, "use", use)
	changed.emit()
	return ""


# ---------------------------------------------------------------------------
# Fixtures


func place_fixture(f: Dictionary) -> String:
	var why := house.fixture_problem(f)
	if why != "":
		return why
	var t := house.fixture_type(f)
	var cost := float(t.get("price", 10))
	var no := _afford(cost)
	if no != "":
		return no
	_snapshot()
	house.fixtures.append(f)
	_charge(t.get("en", "Fixture"), cost)
	changed.emit()
	return ""


func remove_fixture(i: int) -> String:
	if i < 0 or i >= house.fixtures.size():
		return "Nothing to take out."
	var cost := float(costs().get("opening_remove", 2)) * 2.0
	var no := _afford(cost)
	if no != "":
		return no
	_snapshot()
	var t := house.fixture_type(house.fixtures[i])
	house.fixtures.remove_at(i)
	_charge("%s taken out" % t.get("en", "Fixture"), cost)
	changed.emit()
	return ""


## The fixture whose footprint holds cell c on storey s, or -1.
func fixture_at(s: int, c: Vector2i) -> int:
	for i in house.fixtures.size():
		var f: Dictionary = house.fixtures[i]
		if int(f["s"]) == s and house.fixture_rect(f).has_point(c):
			return i
	return -1


# ---------------------------------------------------------------------------
# Facade


## Choose the gable ("gable") or the facade's decoration ("decor").
func set_facade(key: String, value: String) -> String:
	var table: Dictionary = kit.get("gables" if key == "gable" else "decor", {})
	if not table.has(value):
		return "Unknown choice."
	if house.facade.get(key, "") == value:
		return "The facade already has it."
	var t: Dictionary = table[value]
	var cost := float(t.get("price", 0))
	if key == "gable":
		# Taking the old gable down is work whatever goes up.
		cost += 25.0
	var no := _afford(cost)
	if no != "":
		return no
	_snapshot()
	house.facade[key] = value
	_charge(t.get("en", value), cost)
	changed.emit()
	return ""
