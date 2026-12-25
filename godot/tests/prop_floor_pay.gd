# QB1: does a floor pay in good time? Crews of bots play whole floors with the home server's rules (tests/floor_pay.gd
# says how each way is played) and this file holds what they found:
#   1. The careful way, what the floor teaches, never earns nothing.
#   2. Some way fills the floor inside FILL_IN minutes in the middle play of the seeds.
#   3. Where a floor fails (2) today it stands in KNOWN with its number: how much of the floor's amount its best way has
#      recorded after FILL_IN minutes, in 100. The test goes red when that gets worse (see WORSE), and it goes
#      red when the floor is cured and the note is still here: then take the note out.
#   4. No way of those people play for the pay fills the Ward or the Arboretum sooner than FASTEST.
#   5. With fair_pay off, or on with the old numbers set, a whole played floor is the one it was; and the live settings at
#      today's values change nothing at all.
# Without --full (the commit check, the whole suite) only crews of two, one play each: careful until the first credits,
# and the floors whose quickest way takes a minute or two. The rest by hand:
#   node godot/tools/godot.mjs test --full prop_floor_pay   every floor and crew, SEEDS plays each (two hours)
# The table for people: tests/run_floor_pay.gd.
extends RefCounted

const T = preload("res://tests/t.gd")
const FP = preload("res://tests/floor_pay.gd")
const Settings = preload("res://sim/settings.gd")
const Run = preload("res://sim/run.gd")

const FILL_IN := 720.0
## PAY2: the Arboretum filled in 40 seconds and the Ward in 30. By the middle play.
const FASTEST := {"arboretum": 120.0, "ward": 120.0}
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
## None since PAY2 (the Annex for two or more was: 69, 37 and 18 in 100 of what it asked for two, four and eight).
const KNOWN := {}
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
	for way: String in ["hide", "bold", "careful", "search"]:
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
		var least := float(FASTEST.get(key.get_slice("/", 0), 0.0))
		t.check(not filled or float(row[0]) >= least, "%s: not before %s (%s, played %s)" % [key, FP.mmss(least), FP.mmss(row[0]), row[2]])
		return
	t.check(not filled, "%s is a known fault, but now it fills in %s: take it out of KNOWN" % [key, FP.mmss(row[0])])
	t.check(filled or float(row[1]) >= float(KNOWN[key]) * WORSE, "%s, a known fault, has got worse: %d in 100, was %d" % [key, row[1], KNOWN[key]])

## PAY2: two or more on the Annex: whoever walks off alone from the first chase never fills the floor with it, or the half.
func test_one_chase_is_half_the_annex(t: T) -> void:
	var paid := 0.0
	for k in (2 if not t.full else SEEDS):
		var r := FP.play("annex", 2, "trick", k)
		paid = maxf(paid, float(r["first"]) / float(r["needed"]))
		t.check(float(r["first"]) <= Run.ANNEX_CHASE_MOST * float(r["needed"]) + 1.0, "play %d: the first chase paid %.0f of %d" % [k, r["first"], r["needed"]])
	t.check(paid > Run.ANNEX_CHASE_MOST * 0.8, "and one of them nearly that half: %.2f" % paid)

## Four in four houses of the Ward: whoever hides where he does not look takes nothing from whoever he looks for.
func test_the_ward_fills_from_four_houses(t: T) -> void:
	if not t.full:
		t.note("only with --full (tests/prop_fair_pay.gd holds the rule)")
		return
	var apart := FP.table("ward", 4, "apart", SEEDS)
	t.check(float(apart["median"]) >= 0.0, "four in four houses fill it in %s (%d in 100)" % [FP.mmss(apart["median"]), roundi(100.0 * FP.median(apart["shares"]))])

## The numbers from before PAY2, for its settings.
const OLD := {&"annex.two": 200.0, &"annex.each": 100.0, &"annex.chase_most": 0.0, &"ward.hide_most": 0.0, &"groundskeeper.pay_far": 150.0, &"groundskeeper.pay_near": 300.0}

## Today's numbers written out are the same as none, and the old numbers the same as without fair_pay: the same play, to
## the last credit.
func test_todays_numbers_change_nothing(t: T) -> void:
	var today := {&"annex.two": 0.0, &"annex.each": 0.0, &"annex.chase_most": 0.0, &"ward.hide_most": 0.0, &"groundskeeper.pay_come": 0.0, &"groundskeeper.pay_far": 0.0, &"groundskeeper.pay_near": 0.0, &"ward.quota": 0.0}
	for id: StringName in today:
		today[id] = Settings.today(id)
	for play: Array in ([["arboretum", "trick"], ["ward", "hide"]] if not t.full else [["arboretum", "trick"], ["ward", "hide"], ["ward", "bold"], ["annex", "careful"]]):
		var name := "%s, %s" % play
		var now := str(FP.play(play[0], 2, play[1], 0))
		t.eq(str(FP.play(play[0], 2, play[1], 0, today)), now, "%s: today's numbers written out" % name)
		var set_old := str(FP.play(play[0], 2, play[1], 0, OLD))
		FP.fair = false
		var before := str(FP.play(play[0], 2, play[1], 0))
		FP.fair = true
		t.eq(set_old, before, "%s: the old numbers are the floor as it was" % name)
		if play[1] != "bold":  # On the Ward they record in the open, which pays as ever.
			t.check(now != before, "%s: (and today's are not)" % name)
		else:
			t.eq(now, before, "%s: nor do today's change it" % name)
