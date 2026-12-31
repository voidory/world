class_name RegionSeason
extends RefCounted
## The year's turn, as the game shows it: the sun's path by the date, the
## grass and the trees (leaves out in spring, turning in October, bare
## through winter), mist, frost, snow and ice. Everything here is a pure
## function of the year's point t (0..1 from 1 March), so RegionDay can
## move through it or hold it at one season.
##
## Sources and confidence:
## - The sun is computed (declination, hour angle) for Amsterdam's 52.4 N:
##   noon about 14 degrees high at midwinter, 38 at the equinoxes, 61 at
##   midsummer; days from about 8.3 to 15.7 hours (solar time) in December
##   and 3.7 to 20.3 in June. Clocks then kept local solar time (sundials,
##   town clocks set by them), so noon here is when the sun is south.
## - Leaves: in Holland most trees leaf in late April and May, turn in
##   October and are bare by late November: general phenology, rounded.
## - Frost: the 1660s fall in the Little Ice Age, when Holland's waterways
##   froze in most winters for weeks (the skating scenes of Avercamp, from
##   about 1608 to 1634, and Aert van der Neer, in the 1650s and 60s, show
##   it). The game freezes every winter from mid-December to mid-February;
##   real winters varied, some mild. Inland water freezes; the open sea and
##   the Binnenzee stay open here (the Zuiderzee did freeze in the hardest
##   winters: a simplification).
## - Snow, the grass's colours and the amounts are the game's choices.

const LAT := 52.4
## The game's days to a season: a year is 12 days, about 3.5 hours of play.
const DAYS_PER_SEASON := 3
const NAMES := ["spring", "summer", "autumn", "winter"]
const MONTHS := ["March", "April", "May", "June", "July", "August", "September", "October", "November", "December", "January", "February"]
## Where a pinned season holds (months from 1 March): early May, mid-July,
## mid-October, mid-January.
const PINNED := [2.0, 4.5, 7.5, 10.4]

## Grass, by month from 1 March (multiplies the ground's colour): the look
## was set for May and August, so those are plain.
const GRASS := [
	[0.0, Color(0.9, 0.9, 0.76)], [1.4, Color(0.96, 1.08, 0.84)], [2.5, Color(1, 1, 1)],
	[4.5, Color(1.04, 1.0, 0.9)], [5.5, Color(1, 1, 1)], [7.0, Color(1.03, 0.97, 0.84)],
	[8.5, Color(0.92, 0.88, 0.74)], [10.0, Color(0.84, 0.83, 0.74)], [12.0, Color(0.9, 0.9, 0.76)],
]
## Leaves' tint while they're on: fresh and yellow-green in spring, darker
## at midsummer.
const LEAF := [
	[0.0, Color(1.15, 1.18, 0.78)], [2.3, Color(1.15, 1.18, 0.78)], [3.6, Color(1, 1, 1)],
	[5.0, Color(0.9, 0.94, 0.88)], [6.5, Color(1, 1, 1)], [12.0, Color(1.15, 1.18, 0.78)],
]
## How grey the days are: winter's low, overcast light (the sun weaker, the
## sky paler and greyer).
const GREY := [[0.0, 0.25], [2.0, 0.0], [6.5, 0.0], [8.0, 0.3], [10.0, 0.6], [12.0, 0.25]]
## Mist's strength through the year: thin on summer nights, thick in autumn.
const MIST := [[0.0, 1.0], [3.0, 0.7], [5.5, 0.7], [7.0, 1.5], [8.5, 1.5], [10.0, 1.2], [12.0, 1.0]]


## Months since 1 March at year point t (0..12).
static func month(t: float) -> float:
	return fposmod(t, 1.0) * 12.0


## Which season (0 spring .. 3 winter).
static func season(t: float) -> int:
	return int(month(t) / 3.0) % 4


## Year point for a pinned season.
static func pinned_t(s: int) -> float:
	return float(PINNED[clampi(s, 0, 3)]) / 12.0


## The sun's declination (degrees) at year point t.
static func declination(t: float) -> float:
	var n := 59.0 + fposmod(t, 1.0) * 365.0
	return -23.44 * cos(TAU / 365.0 * (n + 10.0))


## Sunrise and sunset (solar hours) at year point t.
static func day_span(t: float) -> Vector2:
	var c := -tan(deg_to_rad(LAT)) * tan(deg_to_rad(declination(t)))
	var h0 := rad_to_deg(acos(clampf(c, -1.0, 1.0))) / 15.0
	return Vector2(12.0 - h0, 12.0 + h0)


## The sun's height (degrees, below 0 under the horizon) and bearing
## (degrees from north, clockwise) at solar hour h on year point t.
static func sun(h: float, t: float) -> Vector2:
	var phi := deg_to_rad(LAT)
	var d := deg_to_rad(declination(t))
	var ha := deg_to_rad(15.0 * (h - 12.0))
	var el := asin(sin(phi) * sin(d) + cos(phi) * cos(d) * cos(ha))
	var az := atan2(sin(ha), cos(ha) * sin(phi) - tan(d) * cos(phi))
	return Vector2(rad_to_deg(el), fposmod(rad_to_deg(az) + 180.0, 360.0))


## How the year looks at t: grass and leaf (Color multipliers), bare (0..1,
## the leaves gone), autumn (leaves turned), snow, ice (0..1), mist (a
## factor), frozen (bool: the water bears you, barges are laid up, the
## ground is too hard to dig), grey (0..1, winter's dull light).
static func look(t: float) -> Dictionary:
	var m := month(t)
	var bare := maxf(1.0 - smoothstep(1.0, 2.1, m), smoothstep(7.6, 8.8, m))
	var autumn := smoothstep(6.6, 7.8, m)
	var ice := smoothstep(9.3, 9.7, m) * (1.0 - smoothstep(11.2, 11.6, m))
	var snow := smoothstep(9.6, 10.0, m) * (1.0 - smoothstep(10.9, 11.3, m))
	return {"grass": _cyc(GRASS, m), "leaf": _cyc(LEAF, m), "bare": bare, "autumn": autumn,
		"snow": snow, "ice": ice, "mist": float(_cyc(MIST, m)), "grey": float(_cyc(GREY, m)), "frozen": ice > 0.6}


## The time of year in words: "early May", "mid-January".
static func words(t: float) -> String:
	var m := month(t)
	var f := fmod(m, 1.0)
	var part := "early " if f < 0.34 else ("late " if f > 0.66 else "mid-")
	return part + String(MONTHS[int(m) % 12])


static func _cyc(keys: Array, m: float) -> Variant:
	for i in keys.size() - 1:
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if m >= float(a[0]) and m <= float(b[0]):
			var k := smoothstep(0.0, 1.0, (m - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001))
			if a[1] is Color:
				return (a[1] as Color).lerp(b[1], k)
			return lerpf(float(a[1]), float(b[1]), k)
	return keys[0][1]
