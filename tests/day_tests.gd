extends RefCounted
## Tests for the day going by (RegionDay): the sun's path, the light by the
## hour, the morning mist.

var r: Object


func _init(runner: Object) -> void:
	r = runner


func run() -> void:
	print("the day")
	# Early May (the look's own season): the sun by solar time.
	var may := RegionSeason.pinned_t(0)
	var noon := RegionSeason.sun(12.0, may)
	var span := RegionSeason.day_span(may)
	var rise := RegionSeason.sun(span.x + 0.5, may)
	var set_ := RegionSeason.sun(span.y - 0.5, may)
	r.check(absf(noon.y - 180.0) < 1.0 and noon.x > 45.0 and noon.x < 56.0, "at noon in May the sun stands in the south, %.0f degrees up" % noon.x)
	r.check(rise.y < 90.0 and rise.x > 0.0 and rise.x < 12.0 and set_.y > 270.0 and set_.x < 12.0,
		"it rises low in the east-north-east (%.0f) and sets in the west-north-west (%.0f)" % [rise.y, set_.y])
	r.check(RegionSeason.sun(1.0, may).x < 0.0, "at one in the night it is down")
	var june := RegionSeason.day_span(3.7 / 12.0)
	var dec := RegionSeason.day_span(9.7 / 12.0)
	var mid_s := RegionSeason.sun(12.0, 3.7 / 12.0).x
	var mid_w := RegionSeason.sun(12.0, 9.7 / 12.0).x
	r.check(absf(mid_s - 61.0) < 1.0 and absf(mid_w - 14.2) < 1.0 and absf(june.x - 3.7) < 0.2 and absf(dec.x - 8.3) < 0.2,
		"at 52.4 N: noon at %.0f degrees in June and %.0f in December; up from %.1f h and from %.1f h" % [mid_s, mid_w, june.x, dec.x])
	r.check(is_equal_approx(RegionDay.key_hour(span.x, may), RegionDay.SUNRISE) and is_equal_approx(RegionDay.key_hour(dec.y, 9.7 / 12.0), RegionDay.SUNSET),
		"the day's colours are stretched to the real sunrise and sunset")
	# The afternoon is the painterly look as set (RegionLook).
	var aft := RegionDay.at(16.0)
	r.check((aft[0] as Color).is_equal_approx(Color(1.0, 0.85, 0.62)) and is_equal_approx(float(aft[1]), 1.7) and float(aft[9]) == 0.0,
		"four in the afternoon is the painterly look as it was, without mist")
	var dawn := RegionDay.at(6.0)
	var late := RegionDay.at(10.5)
	r.check(float(dawn[9]) > 0.8 and float(late[9]) < 0.1 and float(RegionDay.at(20.6)[9]) > 0.2,
		"mist lies thick at dawn (%.2f), is gone by mid-morning (%.2f), and comes back over the meadows at dusk" % [float(dawn[9]), float(late[9])])
	r.check(float(RegionDay.at(1.0)[11]) == 1.0 and float(RegionDay.at(12.0)[11]) == 0.0, "windows lit by night, not by day")
	# Blends are continuous: no jump at any keyframe.
	var worst := 0.0
	var h := 0.0
	while h < 24.0:
		var a := RegionDay.at(h)
		var b := RegionDay.at(h + 0.05)
		worst = maxf(worst, absf(float(a[1]) - float(b[1])))
		h += 0.05
	r.check(worst < 0.12, "the light changes smoothly through the day (largest step in 3 minutes: %.3f)" % worst)
	r.check(RegionDay.words(6.5) == "early morning" and RegionDay.words(23.0) == "night" and RegionDay.words(13.0) == "midday", "parts of the day in words")
	print("the year")
	var jan := RegionSeason.look(RegionSeason.pinned_t(3))
	var jul := RegionSeason.look(RegionSeason.pinned_t(1))
	var oct := RegionSeason.look(RegionSeason.pinned_t(2))
	var spr := RegionSeason.look(RegionSeason.pinned_t(0))
	r.check(float(jan["bare"]) == 1.0 and float(jul["bare"]) == 0.0 and float(spr["bare"]) < 0.1 and float(oct["autumn"]) > 0.6 and float(oct["bare"]) < 0.3,
		"leaves: bare in January, out by early May, full in July, turned in October")
	r.check(bool(jan["frozen"]) and float(jan["snow"]) > 0.5 and not bool(jul["frozen"]) and not bool(oct["frozen"]) and not bool(RegionSeason.look(11.8 / 12.0)["frozen"]),
		"frost and snow in January; none in July or October, thawed by late February")
	r.check(float(oct["mist"]) > float(jul["mist"]), "more mist in autumn than summer")
	r.check(RegionSeason.words(RegionSeason.pinned_t(3)) == "mid-January" and RegionSeason.words(0.0) == "early March", "the time of year in words")
	var d := RegionDay.new()
	d.hour = 7.0
	var start := d.year()
	d.set_hour(7.0 + 24.0 * 4 * RegionSeason.DAYS_PER_SEASON)
	var later := d.year()
	d.pin_season(3)
	var held := d.frozen()
	d.free()
	r.check(absf(start - later) < 0.001 and RegionSeason.words(start) == "mid-April" and held,
		"a new game starts in mid-April; a year is %d days; a held winter is frozen" % (4 * RegionSeason.DAYS_PER_SEASON))
