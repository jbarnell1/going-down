# UX1: the few key prompts a brand-new player is shown once (client only; nothing here reaches the host).
#   - The practice floor, out of the car: one step at a time, each gone for good once done: the lamp (L), then the
#     instrument (E), then a flare (its slot's key, then a click). Never in the car.
#   - A run's first floor below home: the instrument (E) once out of the car, until it is raised once out of the car
#     (in the car nothing records, so a raise there does not count).
#   - SM2: the practice floor, after the instrument step, while it is held up and until the floor's first credit: one
#     line on how the instrument itself works (it goes by distance; where it points does nothing). True of every
#     resident, so it says nothing about any resident's rule.
# The step words name a key and an action only, never what the instrument picks up or anything about a resident.
extends RefCounted

const LAMP := "L  LAMP"
const INSTRUMENT := "E  INSTRUMENT OUT"
const FLARE_IN_HAND := "CLICK  THROW A FLARE"
const FLARE_SLOT := "%d THEN CLICK  THROW A FLARE"
## SM2: how the instrument works (sim/instrument.gd: straight distance only, nothing reads where it points).
const RECORD := "GET CLOSE. NO NEED TO AIM"

## AV7V: whether `line` is one of these teaching lines. They are read once and are about nothing in front of the player,
## so the HUD draws them low (client/hud.gd is_low), off what comes down the middle of the picture. A prompt for doing
## something at a thing (F, HOLD F) is not one: it stays where the eye is.
static func is_step(line: String) -> bool:
	return line in [LAMP, INSTRUMENT, RECORD] or line.ends_with(FLARE_IN_HAND.trim_prefix("CLICK"))

var lamp_done := false
var inst_done := false
var flare_done := false
## The run's first floor below home, as "day/depth" ("" until one is reached).
var first_floor := ""

func reset() -> void:
	lamp_done = false
	inst_done = false
	flare_done = false
	first_floor = ""

## This frame: whether this player's instrument is raised, whether they are aboard the car, and the frame's new events
## (this player's own lamp switch and flare mark those steps done). A raise aboard does not count.
func note(raised: bool, events: Array, my_id: String, aboard := false) -> void:
	if raised and not aboard:
		inst_done = true
	for e: Variant in events:
		if not e is Dictionary or str((e as Dictionary).get("playerId", "")) != my_id:
			continue
		match str((e as Dictionary).get("type", "")):
			"lampSwitched":
				lamp_done = true
			"flareUsed":
				flare_done = true

## The practice floor's one line for now. `out`: on your feet outside the car; `has_lamp`: you carry a lamp;
## `flare_slot`: the slot (0-based) holding a flare, or -1; `flare_in_hand`: that slot is the one in your hand;
## `raised`: your instrument is up now; `recorded`: the floor's credits so far (the host's quota block; -1 unknown).
func practice_line(out: bool, has_lamp: bool, flare_slot: int, flare_in_hand: bool, raised := false, recorded := -1) -> String:
	if not out:
		return ""
	if has_lamp and not lamp_done:
		return LAMP
	if not inst_done:
		return INSTRUMENT
	if raised and recorded == 0:
		return RECORD
	if flare_slot >= 0 and not flare_done:
		return FLARE_IN_HAND if flare_in_hand else FLARE_SLOT % (flare_slot + 1)
	return ""

## Whether (`day`, `depth`) is the run's first floor below home (the first one asked about with depth above 0).
func is_first_floor(day: int, depth: int) -> bool:
	if depth <= 0:
		return false
	var k := "%d/%d" % [day, depth]
	if first_floor == "":
		first_floor = k
	return k == first_floor

## Whether a player is out on a floor open to walk (the phase of the snapshot, and the player's own `aboard`): only
## then is the first floor's instrument line shown. Aboard with the doors open is not out.
static func out_on_floor(phase: String, aboard: bool) -> bool:
	return phase in ["unloading", "away", "coming"] and not aboard

## A run's first floor: the instrument's line once out of the car (`out`: off the car, the floor open to walk), until
## the instrument is raised once out of the car.
func first_floor_line(first: bool, out: bool) -> String:
	return INSTRUMENT if first and out and not inst_done else ""
