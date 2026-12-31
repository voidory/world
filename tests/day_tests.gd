extends RefCounted
## Tests for the day going by (RegionDay): the sun's path, the light by the
## hour, the morning mist.

var r: Object


func _init(runner: Object) -> void:
	r = runner


func run() -> void:
	print("the day")
	var noon := RegionDay.sun_angles(13.1)
	var rise := RegionDay.sun_angles(RegionDay.SUNRISE + 0.5)
	var set_ := RegionDay.sun_angles(RegionDay.SUNSET - 0.5)
	r.check(absf(noon.y - 180.0) < 5.0 and noon.x > 45.0, "at one o'clock the sun stands in the south, %.0f degrees up" % noon.x)
	r.check(rise.y < 90.0 and rise.x > 0.0 and rise.x < 12.0 and set_.y > 270.0 and set_.x < 12.0,
		"it rises low in the east-north-east (%.0f) and sets in the west-north-west (%.0f)" % [rise.y, set_.y])
	r.check(RegionDay.sun_angles(2.0).x < 0.0, "at two in the night it is down")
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
