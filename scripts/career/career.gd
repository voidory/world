class_name Career
extends RefCounted
## The player's standing between jobs: the year, the purse, reputation,
## how far each district has been pulled along the taste curve, what has
## been done, and the job in hand. One shared instance (Career.current)
## carries it from the town board into a job scene and back; it saves to
## user://career.json.
##
## Jobs: a commission (a client's room or house, paid a fee) or a spec
## house (bought on credit, renovated, sold to whoever offers most).
## Each finished job moves the year on (taste years_per_job).

const SAVE := "user://career.json"
const COMMISSIONS := [
	{"id": "weduwe_corsten", "scene": "res://scenes/prototype.tscn", "what": "Furnish her voorhuis"},
	{"id": "koopman_mol", "scene": "res://scenes/region.tscn", "what": "Bring his house of 1600 up to date", "address": "koopman_mol"},
]
const RENOVATION := "res://scenes/renovation.tscn"
const BOARD := "res://scenes/town_board.tscn"
## The region, the game's hub: the board's way out leads back into it.
const REGION := "res://scenes/region.tscn"

static var current: Career

## Where save() writes (tests point this elsewhere).
var save_path := SAVE

var taste: Taste
var market: Market
var kit: Dictionary
var clients: Dictionary

var year := 1663
var purse := 150.0
var reputation := 0.0
var nudges := {}
var done: Array = []
var history: Array = []
## The job in hand: {} or {kind: "commission", id} or {kind: "spec", listing,
## price, works, bought, seasons, house (saved state while working)}.
var job := {}
## The region's yard and garden commissions (data/gardens_1660.json): taken
## here or at the client's door, worked out in the region.
var gardens := {}
## Houses that stand at an address in the region (RegionSites.ADDRESSES), as
## they are now once work on them is done: address id -> HouseData dict.
var houses := {}
## The old cores' street fronts that have changed since built
## (StreetHouses.fronts_dict), and the year the street was last brought to.
var street := {}
var street_year := 0
## The sketchbook: what you've studied (Study entry id -> {year, where}).
var notes := {}
## The clients' canal houses as they stood before any work (address id ->
## HouseData), from StreetHouses.address_houses; set by the region, not saved.
var base_houses := {}
## How many canal-house clients are asking at once (data/clients_1660.json,
## "commission"): the ones needing least reputation first.
const OPEN_AT_ONCE := 3


static func get_or_new() -> Career:
	if current == null:
		current = Career.new()
	return current


func _init() -> void:
	taste = Taste.load_file()
	kit = JSON.parse_string(FileAccess.get_file_as_string("res://data/building_1660.json"))
	clients = JSON.parse_string(FileAccess.get_file_as_string("res://data/clients_1660.json"))
	market = Market.load_file(taste, kit)
	var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/gardens_1660.json"))
	gardens = g.get("commissions", {}) if g is Dictionary else {}
	for id: String in gardens:
		clients[id] = gardens[id]["client"]
	year = taste.start_year


func nudge(district: String) -> float:
	return float(nudges.get(district, 0.0))


## Where a district's taste stands this year.
func district_year(district: String) -> float:
	return taste.district_year(district, year, nudge(district))


# -- what's on offer ----------------------------------------------------------------------

func commissions() -> Array:
	var out := []
	for c in COMMISSIONS:
		if not c["id"] in done:
			var who: Dictionary = clients.get(c["id"], {})
			out.append({"id": c["id"], "scene": c["scene"], "what": c["what"], "client": who,
				"district": who.get("district", "oude_kade"), "address": c.get("address", "")})
	for c: Dictionary in street_offers():
		var cm: Dictionary = c["commission"]
		out.append({"id": c["id"], "scene": REGION, "what": cm["what"], "client": c, "district": c.get("district", "oude_kade"),
			"address": c["id"], "locked": reputation < float(cm.get("need", 0)), "need": float(cm.get("need", 0))})
	for id: String in gardens:
		if not id in done:
			var gd: Dictionary = gardens[id]
			var need := float(gd.get("reputation_needed", 0))
			out.append({"id": id, "scene": REGION, "what": gd["what"], "client": gd["client"], "district": gd["client"].get("district", ""),
				"region": true, "locked": reputation < need, "need": need})
	return out


## The canal-house clients asking now: not yet served, their year come, at
## most OPEN_AT_ONCE of them (least reputation needed first; the job in hand
## counts as one). Each is the client's data with its "id".
func street_offers() -> Array:
	var all := []
	for id: String in clients:
		var c: Dictionary = clients[id]
		if not c.has("commission") or id in done:
			continue
		if year < int(c["commission"].get("from_year", 0)):
			continue
		var x := c.duplicate()
		x["id"] = id
		all.append(x)
	all.sort_custom(func(a, b): return float(a["commission"].get("need", 0)) < float(b["commission"].get("need", 0)) \
		or (float(a["commission"].get("need", 0)) == float(b["commission"].get("need", 0)) and String(a["id"]) < String(b["id"])))
	return all.slice(0, OPEN_AT_ONCE)


func listings() -> Array:
	var out := []
	for l in market.data["listings"]:
		var d := taste.district(l["district"])
		var need := float(d.get("reputation_needed", 0))
		var x: Dictionary = l.duplicate()
		x["price"] = market.asking_price(l, year, nudge(l["district"]))
		x["locked"] = reputation < need
		x["need"] = need
		out.append(x)
	return out


# -- commissions ----------------------------------------------------------------------------

func take_commission(id: String) -> Dictionary:
	for c in commissions():
		if c["id"] == id and not c.get("locked", false):
			job = {"kind": "garden" if c.get("region", false) else "commission", "id": id, "scene": c["scene"]}
			if c.get("address", "") != "":
				job["address"] = c["address"]
			if c.get("region", false):
				job["spent"] = 0.0
			return job
	return {}


## The house at an address as it stands: the work in hand on it, else as
## it was left after the last job, else as its client's data has it.
func house_at(address: String) -> HouseData:
	if job.get("address", "") == address and not (job.get("house", {}) as Dictionary).is_empty():
		return HouseData.from_dict(job["house"], kit)
	if houses.has(address):
		return HouseData.from_dict(houses[address], kit)
	for c in COMMISSIONS:
		if c.get("address", "") == address:
			return HouseData.load_file(String(clients[c["id"]].get("house", "")), kit)
	if base_houses.has(address):
		return HouseData.from_dict((base_houses[address] as HouseData).to_dict(), kit)
	return null


## The commission whose house is at an address, or "".
func client_at(address: String) -> String:
	for c in COMMISSIONS:
		if c.get("address", "") == address:
			return c["id"]
	if clients.has(address) and (clients[address] as Dictionary).has("street_house"):
		return address
	return ""


## house: the house as handed over, for a house commission. Like a sale, it
## moves the client's district on when it is ahead of it (or holds it back).
## Reputation for a hand-in that did well, on top, if you studied the
## client's house or yard before handing it in (Career.notes "client:<id>").
const READ_THE_PLACE := 1.0
## Reputation, once, for studying every entry of a kind (all the gables...).
const KNOW_A_KIND := 1.0


## Whether you studied the client's house or yard (F).
func read_the_place(id: String) -> bool:
	return notes.has("client:" + id)


## Hands a commission in: the fee, the reputation (with READ_THE_PLACE if
## earned). Returns the extra reputation that studying brought.
func finish_commission(fee: float, rep: float, house: HouseData = null) -> float:
	var extra := READ_THE_PLACE if rep > 0.0 and read_the_place(String(job.get("id", ""))) else 0.0
	rep += extra
	var who: Dictionary = clients.get(job.get("id", ""), {})
	var d: String = who.get("district", "")
	if house != null and d != "":
		nudges[d] = taste.nudge_after_sale(d, house, year, nudge(d))
	purse += fee
	reputation += rep
	done.append(job.get("id", ""))
	history.append({"year": year, "what": "Commission for %s" % who.get("name", "a client"), "money": fee, "reputation": rep})
	job = {}
	year += taste.years_per_job
	save()
	return extra


## Records what was studied. Returns the kinds (Study groups) known in full
## by this, each paying KNOW_A_KIND once.
func learn(ids: Array, where: String, study: Study) -> Array:
	var known: Array = []
	for id: String in ids:
		if not notes.has(id):
			notes[id] = {"year": year, "where": where}
	for g: Dictionary in study.groups():
		var all := study.ids_in(g["id"])
		if notes.has("known:" + String(g["id"])) or all.is_empty():
			continue
		if all.all(func(x): return notes.has(x)):
			notes["known:" + String(g["id"])] = {"year": year}
			reputation += KNOW_A_KIND
			known.append(g)
	return known


# -- spec houses ----------------------------------------------------------------------------

## Buy a listed house on credit. Returns why not, or "".
func buy(listing_id: String) -> String:
	for l in listings():
		if l["id"] == listing_id:
			if l["locked"]:
				return "Buyers on the %s won't deal with a designer of your reputation yet (%d needed)." % [taste.district(l["district"])["name"], int(l["need"])]
			job = {"kind": "spec", "listing": listing_id, "district": l["district"], "price": float(l["price"]),
				"works": 0.0, "bought": year, "seasons": 0, "house": {}}
			return ""
	return "No such house."


## How much may be spent on works: the lender's allowance, or the purse if larger.
func works_allowance() -> float:
	return maxf(float(market.data.get("credit_for_works", 300)), purse)


## Years the debt has run when the house is sold now (the works take a
## job's time, each wait a season adds one).
func spec_years() -> float:
	return float(taste.years_per_job) + float(job.get("seasons", 0))


## What is owed on the spec house: price and works with interest.
func debt() -> float:
	var principal := float(job.get("price", 0.0)) + float(job.get("works", 0.0))
	return roundf(principal * (1.0 + market.interest_rate() * spec_years()))


## The year the house is shown to buyers.
func viewing_year() -> int:
	return int(job.get("bought", year)) + int(spec_years())


func viewing(house: HouseData) -> Array:
	var d: String = job.get("district", "oude_kade")
	return market.viewing(house, d, viewing_year(), nudge(d), int(job.get("seasons", 0)))


## Hold on for other buyers: a season passes and the debt grows.
func wait_season() -> void:
	job["seasons"] = int(job.get("seasons", 0)) + 1


## Sell to a buyer's offer: pay off the debt, keep the rest (or cover the
## loss), earn reputation by how the buyer liked it, nudge the district.
func sell(offer: float, appeal: float, house: HouseData) -> Dictionary:
	var d: String = job["district"]
	var owed := debt()
	var gain := offer - owed
	var rep := roundf(-2.0 + 8.0 * appeal)
	var sold_year := viewing_year()
	var before := nudge(d)
	nudges[d] = taste.nudge_after_sale(d, house, sold_year, before)
	purse += gain
	reputation += rep
	var l := market.listing(job["listing"])
	history.append({"year": sold_year, "what": "Sold %s" % _lower_first(String(l.get("title", "a house"))), "money": gain, "reputation": rep})
	var out := {"offer": offer, "owed": owed, "gain": gain, "reputation": rep, "nudge": float(nudges[d]) - before, "district": d}
	job = {}
	year = sold_year
	save()
	return out


static func _lower_first(t: String) -> String:
	return t.substr(0, 1).to_lower() + t.substr(1)


# -- saving --------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"year": year, "purse": purse, "reputation": reputation, "nudges": nudges, "done": done,
		"history": history, "job": job, "houses": houses,
		"street": street, "street_year": street_year, "notes": notes}


func apply_dict(d: Dictionary) -> void:
	year = int(d.get("year", taste.start_year))
	purse = float(d.get("purse", 150.0))
	reputation = float(d.get("reputation", 0.0))
	nudges = d.get("nudges", {})
	done = d.get("done", [])
	history = d.get("history", [])
	job = d.get("job", {})
	houses = d.get("houses", {})
	street = d.get("street", {})
	street_year = int(d.get("street_year", 0))
	notes = d.get("notes", {})


func save(path := "") -> void:
	var f := FileAccess.open(path if path != "" else save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict(), "  "))


static func load_saved(path := SAVE) -> Career:
	var c := Career.new()
	c.save_path = path
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			c.apply_dict(d)
	current = c
	return c
