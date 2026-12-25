# QB1: does a floor pay in good time? Crews of bots play whole floors with the home server's rules (tests/floor_pay.gd
# says how each way is played) and this file holds what they found:
#   1. The careful way, what the floor teaches, never earns nothing.
#   2. Some way fills the floor inside FILL_IN minutes in the middle play of the seeds.
#   3. Where a floor fails (2) today it stands in KNOWN with its number: how much of the floor's amount its best way has
#      recorded after FILL_IN minutes, in 100. The test goes red when that gets worse (see WORSE), and it goes
#      red when the floor is cured and the note is still here: then take the note out.
#   4. The live settings of this piece at today's values change nothing at all, on a whole played floor.
# Without --full (the commit check, the whole suite) only crews of two, one play each: careful until the first credits,
# and the floors whose quickest way takes a minute or two. The rest by hand:
#   node godot/tools/godot.mjs test --full prop_floor_pay   every floor and crew, SEEDS plays each (two hours)
# The table for people: tests/run_floor_pay.gd.
extends RefCounted

const T = preload("res://tests/t.gd")
const FP = preload("res://tests/floor_pay.gd")

const FILL_IN := 720.0
const SEEDS := 5
## Eight bots are slow to play.
const SEEDS_8 := 3
const CREWS: Array[int] = [1, 2, 4, 8]
## Floors slower than this to play are left out of the quick size.
const QUICK_FILL: Array[String] = ["arboretum", "ward"]
const QUICK_SEEDS := 1
## The Clinic takes the longest of them, and bots already meet its amount in tests/prop_quota_net.gd at every commit.
const QUICK_EARN: Array[String] = ["annex", "playroom", "arboretum", "ward"]
## "floor/crew": the share of the floor's amount (in 100) its best way records in FILL_IN minutes today.
const KNOWN := {
	# Two or more on the Annex: a chase pays only whoever steps in, a few seconds at a time, and the third such reading
	# on pays a fifth. Alone the hunted player is paid for the whole of it, and it fills in two minutes.
	"annex/2": 69, "annex/4": 37, "annex/8": 18,
}
## A known fault has got worse when it falls below this much of its number.
const WORSE := 0.67

func test_careful_earns(t: T) -> void:
	var places: Array = QUICK_EARN if not t.full else FP.FLOORS
	var crews: Array = [2] if not t.full else CREWS
	for place: String in places:
		for n: int in crews:
			var earned := 0.0
			var secs := 0.0
			for k in (QUICK_SEEDS if not t.full else SEEDS):
				var r := FP.play(place, n, "careful", k, {}, FILL_IN, true)
				earned += float(r["earned"])
				secs = maxf(secs, float(r["secs"]))
				if earned > 0.0:
					break
			t.check(earned > 0.0, "%s, %d careful: %.0f credits in the first %s" % [place, n, earned, FP.mmss(secs)])

func test_some_way_fills_it(t: T) -> void:
	var places: Array = QUICK_FILL if not t.full else FP.FLOORS
	var crews: Array = [2] if not t.full else CREWS
	for place: String in places:
		for n: int in crews:
			judge(t, "%s/%d" % [place, n], best_way(place, n, QUICK_SEEDS if not t.full else (SEEDS_8 if n == 8 else SEEDS)))

## The way that does best, of those that play the floor as it is meant (never the no-risk way, nor the trick):
## [its middle time to the amount (-1: never), its middle share in 100, its name].
static func best_way(place: String, n: int, seeds: int, tuning: Dictionary = {}) -> Array:
	var best: Array = [-1.0, -1, ""]
	for way: String in ["hide", "bold", "careful"]:
		if not (FP.WAYS[place] as Array).has(way):
			continue
		var r := FP.table(place, n, way, seeds, tuning, FILL_IN)
		var row: Array = [float(r["median"]), roundi(100.0 * FP.median(r["shares"])), way]
		if float(row[0]) >= 0.0:
			return row
		if int(row[1]) > int(best[1]):
			best = row
	return best

static func judge(t: T, key: String, row: Array) -> void:
	var filled := float(row[0]) >= 0.0
	if not KNOWN.has(key):
		t.check(filled, "%s: filled in %s played %s (%d in 100)" % [key, FP.mmss(row[0]), row[2], row[1]])
		return
	t.check(not filled, "%s is a known fault, but now it fills in %s: take it out of KNOWN" % [key, FP.mmss(row[0])])
	t.check(filled or float(row[1]) >= float(KNOWN[key]) * WORSE, "%s, a known fault, has got worse: %d in 100, was %d" % [key, row[1], KNOWN[key]])

## Today's numbers written out are the same as none: the same play, to the last credit.
func test_todays_numbers_change_nothing(t: T) -> void:
	var today := {&"groundskeeper.pay_come": 100.0, &"groundskeeper.pay_far": 150.0, &"groundskeeper.pay_near": 300.0, &"ward.quota": 100.0}
	t.eq(str(FP.play("arboretum", 2, "trick", 0, today)), str(FP.play("arboretum", 2, "trick", 0)), "the Arboretum with today's numbers written out")
	if t.full:
		t.eq(str(FP.play("ward", 2, "bold", 0, today)), str(FP.play("ward", 2, "bold", 0)), "the Ward with today's numbers written out")
