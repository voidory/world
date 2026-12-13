class_name Market
extends RefCounted
## Houses for sale and the people who might buy them (data/market_*.json).
## A buyer judges a house the way a client does (RenovationJudge, with the
## buyer's own wishes and taste at the district's year); what they like
## sets what they offer, up to what they can pay.

var data: Dictionary
var kit: Dictionary
var taste: Taste


static func load_file(t: Taste, building_kit: Dictionary, path := "res://data/market_1660.json") -> Market:
	var m := Market.new()
	m.data = JSON.parse_string(FileAccess.get_file_as_string(path))
	m.kit = building_kit
	m.taste = t
	return m


func listing(id: String) -> Dictionary:
	for l in data["listings"]:
		if l["id"] == id:
			return l
	return {}


func house_of(l: Dictionary) -> HouseData:
	return HouseData.load_file(l["house"], kit)


## Floor in use (every storey but the attic), in square metres.
static func floor_area(house: HouseData) -> float:
	var a := 0.0
	for s in house.storey_count():
		if s < house.attic():
			a += house.width * house.depth
	return a


## What the house is worth before taste: its floor, the district's wealth.
func base_value(house: HouseData, district: String) -> float:
	return floor_area(house) * float(data.get("value_per_m2", 15)) * float(taste.district(district).get("wealth", 1.0))


## Who lends the money (fictional).
func lender() -> String:
	return String(data.get("interest", {}).get("lender", "a private lender")).split(",")[0]


func interest_rate() -> float:
	return float(data.get("interest", {}).get("rate", 0.04))


## The buyers who come to a viewing in a district in a year (seeded, so a
## viewing is the same if repeated; waiting a season brings others).
func buyers_for(district: String, year: int, season := 0) -> Array:
	var pool: Array = data["buyers"].get(district, [])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d:%d" % [district, year, season])
	var out := []
	for b in pool:
		var x: Dictionary = b.duplicate(true)
		x["district"] = district
		x["means"] = float(b.get("means", 1.0)) * rng.randf_range(0.9, 1.1)
		out.append(x)
	# Not everyone comes every time.
	while out.size() > 2 and rng.randf() < 0.35:
		out.remove_at(rng.randi() % out.size())
	return out


## A viewing: each buyer walks through, says what they think and makes an
## offer. [{buyer, judge, appeal, offer}], best offer first.
func viewing(house: HouseData, district: String, year: int, nudge := 0.0, season := 0) -> Array:
	var base := base_value(house, district)
	var o: Dictionary = data.get("offer", {})
	var out := []
	for b in buyers_for(district, year, season):
		var j := RenovationJudge.judge(house, b, 0.0, taste, float(year), nudge)
		var appeal: float = j["satisfaction"]
		var offer: float = base * float(b["means"]) * (float(o.get("base", 0.3)) + float(o.get("per_appeal", 1.2)) * appeal)
		out.append({"buyer": b, "judge": j, "appeal": appeal, "offer": roundf(offer / 5.0) * 5.0})
	out.sort_custom(func(a, b): return a["offer"] > b["offer"])
	return out


## What a listed house costs: about what an average local buyer would pay
## for it as it stands.
func asking_price(l: Dictionary, year: int, nudge := 0.0) -> float:
	var house := house_of(l)
	var v := viewing(house, l["district"], year, nudge, 99)
	var total := 0.0
	for x in v:
		total += float(x["offer"])
	var mean := total / maxf(v.size(), 1)
	return roundf(mean * float(data.get("asking", {}).get("discount", 0.95)) / 5.0) * 5.0
