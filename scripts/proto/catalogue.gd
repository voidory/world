class_name Catalogue
extends RefCounted
## The period catalogue: every piece the player can buy and place, with its
## date, price, materials, taste tags, placement rule and a sourced style
## note. Data lives in data/catalogue_<period>.json.

const TAGS := ["show", "porcelain", "pictures", "learning", "comfort"]

var period := ""
var items: Array[Dictionary] = []
var _by_id := {}


static func load_file(path: String) -> Catalogue:
	var c := Catalogue.new()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	c.period = data.get("period", "")
	for it: Dictionary in data["items"]:
		var s: Array = it["size"]
		it["size_v"] = Vector3(s[0], s[1], s[2])
		c.items.append(it)
		c._by_id[it["id"]] = it
	return c


func get_item(id: String) -> Dictionary:
	return _by_id.get(id, {})


func categories() -> PackedStringArray:
	var out := PackedStringArray()
	for it in items:
		if not it["category"] in out:
			out.append(it["category"])
	return out


func in_category(cat: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in items:
		if it["category"] == cat:
			out.append(it)
	return out


## Problems with the data, for the tests: missing fields, bad values.
func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	var placements := ["floor", "wall", "top", "ceiling", "table_cover", "seat"]
	for it in items:
		for f in ["id", "name", "en", "category", "kind", "placement", "price", "date", "materials", "size", "note", "source"]:
			if not it.has(f):
				errs.append("%s: missing %s" % [it.get("id", "?"), f])
		if it.get("price", 0) <= 0:
			errs.append("%s: price must be positive" % it["id"])
		if not it.get("placement", "") in placements:
			errs.append("%s: unknown placement %s" % [it["id"], it.get("placement")])
		for t in it.get("tags", {}):
			if not t in TAGS:
				errs.append("%s: unknown tag %s" % [it["id"], t])
		if String(it.get("note", "")).length() < 40:
			errs.append("%s: style note too short" % it["id"])
	return errs
