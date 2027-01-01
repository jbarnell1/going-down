# The cheerful synthetic announcer (H5): plays the right recorded line for each moment, one at a time,
# at one even loudness (the recordings are all at -16 LUFS; the Voice bus is a band-limited speaker
# with a compressor), never the same line twice running (each moment's lines are dealt from a shuffled
# deck), with subtitles. The moments and what triggers them follow src/game/announcer.ts onEvents.
#
# The Playroom's count (client/hide_view.gd; docs/floors/playarea.md 10): say_count(line, text) shows
# every line as a caption in the pixel font and plays its recording by id (client/count_lines.gd, T15i),
# not through request() (that deals a random line of a moment). The lines go on their own player; the
# numbers on another, each stopping the one before. Both are on the Voice bus, like this player.
#
# The floor quota met ("quotaMet", North Star C9): the moment "quota" (quota_1 to quota_3).
#
# The hints (docs/floors/announcer-hints.md, AH1): hint(id) asks client/hints.gd's gate, and a hint goes
# through the same queue as every line, with these differences: it starts only when none of the three
# players is playing and the count allows (Hints.may_start); it never cuts a line; it is heard only once
# it starts (a cut hint is given back); it lives 6 s in the queue (3 s at priority 4). "Replaces": where
# a hint stands in for a line (hint_board for "arrived", the arrival hints for "doors"), the line is
# asked for only when the gate refuses the hint. The conditions only this screen knows (winded, a hide,
# your own status, the waiting car) are client/hint_cues.gd's. The player's record of what they have
# heard (the first-timer hints retire after two nights) and HINTS: ON / OFF are kept in user://hints.cfg.
#
# Lines the place makes wrong (announcer-hints.md 4): doors_1 and slip_2 (a hospital) are dealt only on
# the Clinic; arrived_5 and blackout_3 (running) are never dealt on the Playroom.
#
# The waiting car (FD4) and nobody coming back (findables-and-day.md): the moments "car_waiting" (asked
# for by hint_cues.gd with the panel's CAR WAITING FOR as a second caption line) and "day_wiped" (home
# after a wipe that took someone's upgrade).
#
# The day quota (FD3, findables-and-day.md "The lines"): "bankRefused" asks for "bank_refused" (one line dealt
# per refusal, never the same twice running) in place of that bell's ride line, and "dayMet" for "day_met";
# both with the caption "EARNED 1650 OF 2400" from the event (the recordings carry no numbers); a day_met
# line stands in for the floor's quota line only on the same tick (the caption explains both gates). hint_day
# stands in for the ride line on the night's first ride down of its first day (days on), never in a night that began
# on the practice floor.
#
# FT1, the first floors of a night. On the practice floor the lines about the car, BANK and DOWN, and the day are neither
# asked for nor counted (client/hints.gd TABLE "never"): the first real boarding is the night's first. The first real
# floor opens with the job line (hint_job), then the Tenant's (tenant_beat waits for it). The BANK and DOWN line
# (hint_vote) stands in for "your car is here" at the first boarding where BANK is open. As the doors open at home, after
# the banked line, hint_home says where to spend, once a night and only while the windows are open; hint_bed comes later.
# Your own down line asks for a friend only while one is on their feet.
#
# The Tenant clock at zero (TT1, "tenantArrived"; client/tenant_clock.gd): TENANT_DELAY_MS after the door slam, the
# moment "tenant" (tenant_1: the crew failed to reach quota in time) or, when the floor's quota was already met,
# "tenant_met" (tenant_met_1), so the line never lies. Without a recording, its words as a caption.
class_name Announcer
extends Node

const CountLines = preload("res://client/count_lines.gd")
const Hints = preload("res://client/hints.gd")
const DayCaption = preload("res://client/day_view.gd")
const FloorQuota = preload("res://client/quota_view.gd")
const TenantClock = preload("res://client/tenant_clock.gd")

const EXPIRE_MS := 4000
const EXPIRE_LONG_MS := 9000
const EXPIRE_BOARD_MS := 12000
const GAP_MS := 450
# These announcements describe a momentary elevator or call state. Do not carry them past the search cue.
# Quota is retained separately when the latest floor still allows the crew to call.
const SEARCH_TRANSIENT := ["quota", "called", "arrived", "left", "doors", "bell", "lights", "board"]
## The floor quota met, when no "quota" line is recorded.
const QUOTA_CAPTION := "Quota met! The car may now be called."
const FLOOR_STILL_NEEDED := " FLOOR QUOTA STILL NEEDED TO CALL."
## The player's own hint record and setting.
const SAVE_PATH := "user://hints.cfg"
## Lines dealt only on some places: id -> the places it may be dealt on ("only") or never ("never").
const PLACE_ONLY := {"doors_1": ["clinic"], "slip_2": ["clinic"]}
const PLACE_NEVER := {"arrived_3": ["orientation"], "arrived_5": ["playroom"], "blackout_3": ["playroom"], "bell_3": ["reactor"]}
## The Tenant clock's line comes this long after the door slam, and its words when no line is recorded.
const TENANT_DELAY_MS := 1000
const TENANT_CAPTIONS := {"tenant": "Time's up! Your crew has failed to reach quota in time. The Tenant will see you now.",
	"tenant_met": "Time's up! Your quota was met, well done. The Tenant is here all the same."}
## HUD1 (the owner, 21 Nov: "use voices to announce tenant updates ... 'Tenant arrives in one minute, I'd hurry up if I
## were you...'"): the Tenant clock's moments (client/tenant_clock.gd step): the doors, 5:00, 2:00, 1:00. Three lines
## each, dealt without repeating the last. Captions only until recordings exist (assets/voice/<voice>/<id>.mp3 and the
## manifest): a missing recording is silent, its words shown. "tenant_doors" carries the floor's own minutes from the
## host's setting ({m}); its recordings (which say ten) are played only when the clock is ten minutes.
const TENANT_BEAT_LINES := {
	"tenant_doors": [
		["tenant_doors_1", "Doors open. The Tenant is expected in {m} minutes. Do keep busy."],
		["tenant_doors_2", "Welcome to the floor. You have {m} minutes before the Tenant comes down. The company suggests you use them."],
		["tenant_doors_3", "This floor allows {m} minutes before the Tenant arrives. The clock started when the doors did."],
	],
	"tenant_five": [
		["tenant_five_1", "Five minutes until the Tenant arrives. An excellent time to look productive."],
		["tenant_five_2", "The Tenant arrives in five minutes. Anything worth recording is worth recording now."],
		["tenant_five_3", "Five minutes remain before the Tenant. The company thanks you for your continued effort."],
	],
	"tenant_two": [
		["tenant_two_1", "Two minutes until the Tenant arrives. Sensible crews are already thinking about the lift."],
		["tenant_two_2", "The Tenant arrives in two minutes. The company does not reimburse lateness."],
		["tenant_two_3", "Two minutes remain. Do wrap up whatever it is you are doing."],
	],
	"tenant_one": [
		["tenant_one_1", "Tenant arrives in one minute. I'd hurry up if I were you."],
		["tenant_one_2", "One minute until the Tenant arrives. Consider this your final courtesy notice."],
		["tenant_one_3", "The Tenant arrives in one minute. The company wishes you a brisk walk to the lift."],
	],
}
const TENANT_BEAT_PRIORITY := 3
var _tenant_beat_last := {}
## What the Tenant's moments said ({moment, id, text, at}: tests).
var tenant_said: Array = []

## IV1 (game night fixes; the review in .local/reviews, items 2 to 7). Danger lines: a player taken, a player down.
## They wait in the queue DANGER_LIFE_MS (not 3 or 4 s), go ahead of every other line of their priority, and a
## danger hint refused only for spacing is queued anyway (the gate's spacing is checked again when it starts). They
## never cut a line the old rules would not cut (announcer-hints.md 4: hints never cut): they outlive it.
const DANGER := ["taken", "hint_down_crew", "hint_down_you"]
const DANGER_LIFE_MS := 30000
## FT1: the practice floor's place, and how long the first floor's job line and the line at home wait in the queue for the
## line before them (and for the gate's spacing) in place of a hint's few seconds.
const PRACTICE := "orientation"
const JOB_WAIT_MS := 12000
const HOME_WAIT_MS := 40000
## FT1: the lines at the car wait this long (the line about the lights coming back can outlast a hint's few seconds).
const BOARD_WAIT_MS := 12000
const BOARDING: Array[String] = ["hint_vote", "hint_board"]
## POL-C: lines that outlive what they describe. A danger line may wait 30 s, and any line waits behind a long one, so a
## line whose state has ended by the time it would start is dropped from the queue, and cut if it is being said (the
## pattern of quotaMet and hint_call_dead). On these events (the down hints, the Tenant's clock and the Ward's lift have
## their own rules below: _drop_stale_downs, tenantArrived, WARD_STALE):
##  - carLeft: the car is gone, so "your car is here", "board", "step off", the vote and the call lines are false.
##  - carArrived: "your car is on its way" and "that button works when..." are past.
##  - dayMet: "BANK is locked" is false.
##  - rodeDown / rodeUp (_new_floor): everything about the floor left behind.
## STALE_CUT: of those, the ones also cut mid-line (an instruction to do what can no longer be done). "bell" ("Doors
## closing!") is not cut: it was true when it started and the car leaving finishes it.
const STALE_ON := {
	"carLeft": ["arrived", "lights", "bell", "called", "quota", "hint_board", "hint_straggler", "hint_car_stay",
		"hint_car_here", "hint_vote", "hint_bank_locked", "hint_call_dead", "car_waiting"],
	"carArrived": ["called", "hint_call_dead"],
	"dayMet": ["hint_bank_locked"],
}
const STALE_CUT := ["arrived", "lights", "called", "quota", "hint_board", "hint_straggler", "hint_car_stay", "hint_car_here",
	"hint_vote", "hint_bank_locked", "hint_call_dead", "car_waiting"]
## The floor's own lines, dropped (and cut) when the crew rides away from it.
const FLOOR_BOUND := ["hint_down_crew", "hint_down_you", "hint_out", "quota", "called", "hint_call_dead", "blackout", "lights",
	"hint_listen", "tenant_doors", "tenant_five", "tenant_two", "tenant_one", "tenant", "tenant_met", "hint_hide_idle",
	"hint_play_table", "hint_play_no_run", "hint_play_instruments"]
const TENANT_BEATS := ["tenant_doors", "tenant_five", "tenant_two", "tenant_one"]
## The Ward's lift lines a later one makes false: cue -> the cues it drops (and cuts).
const WARD_STALE := {
	"ward_called": ["ward_station"],
	"ward_lift_returned": ["ward_lift_departed", "ward_lift_last_minute", "ward_station", "ward_called"],
	"ward_lift_final_call": ["ward_lift_departed", "ward_lift_last_minute", "ward_station", "ward_called"],
	"ward_lift_closed": ["ward_lift_departed", "ward_lift_last_minute", "ward_lift_returned", "ward_lift_final_call", "ward_station", "ward_called"],
	"ward_left_behind": ["ward_lift_departed", "ward_lift_last_minute", "ward_lift_returned", "ward_lift_final_call", "ward_station", "ward_called"],
}
## POL-C: who is down on this screen's floor now and by what ("danger", "catch", ...: the "downed" event's `by`). The
## crew's down hint stays only while someone other than me is still down; and a player taken out after a danger's
## down is never announced with a line that says the staff found them.
var _down := {}
## The "taken" lines that say a resident did it (the manifest's words): never dealt for a danger's down.
const STAFF_TAKEN := ["taken_4"]
var _taken_not_staff := false
## The Ward's colleagues on hold now (ward_hung / ward_cut): "please cut them down" goes when nobody is.
var _ward_hung := 0
## RUN1: "please cut them down" is said only while someone could. A struggle in the web (sim/ward/state.gd
## step_struggles: a lone faller with no crewmate able, by the host's own "able") arrives in the same tick as the hang,
## so its start drops the queued line before it is heard; its stop (a helper able again) says the line once for them.
## By id: struggling now, and those whose stop has had its line (once a floor).
var _ward_alone := {}
var _ward_stop_said := {}

## While the ride-up reel or the prison's cassette plays (hold_chatter), only these may speak.
const HOLD_EXEMPT := ["taken", "hint_down_crew", "hint_down_you", "wipe"]
## The Ward's lift lines (assets/ward/voice/<voice>/; their words as recorded, assets_src/voice/ward_lines.mjs),
## through this queue like every other line: subtitled, on the Voice bus at this player's level, one at a time.
const WARD_LINES := {
	"ward_lift_departed": "Your lift returns in ten minutes. Do enjoy the neighbourhood.",
	"ward_lift_last_minute": "One minute until collection. Perhaps finish the viewing another day.",
	"ward_lift_returned": "Your lift is here. Step aboard, please.",
	"ward_lift_final_call": "Ten seconds to departure. Mind the doors.",
	"ward_lift_closed": "Doors closed.",
	"ward_station": "The call button is in another house. Do enjoy the neighbourhood.",
	"ward_called": "Your lift has been called. Please wait where you are.",
	"ward_hung": "A colleague is currently on hold. Please cut them down at your convenience.",
	"ward_cut": "Welcome back, colleague. Your hold has ended.",
	"ward_left_behind": "The lift has departed. You are, of course, welcome to stay.",
}
const WARD_PRIORITY := 3
## Lines whose words are no longer true anywhere: "Welcome back to the surface" (the prison is under the lid) and
## "storage halls" (there are none). PO2: and one that says how the Minder finds people, which is for a crew to find out.
## MP1d: and the two said after a count, which explained the health bar (its rates stand under it with DISPLAY held).
## Kept as recordings, never dealt.
## WR2: and "Now it is angry. Now it is worth recording": it is asked for as a count starts, when one hides, and after the
## search the anger is gone.
const RETIRED := ["banked_3", "ride_2", "hint_play_instruments_2", "hint_play_no_run_2", "hint_play_after_1", "hint_play_after_2"]
## AV7A: "keep your arms, legs and hopes inside the car. Going down shortly" was one of the greetings, and a greeting is
## said as the doors open: the crew walked off under it. It is a line of the ride down, said only while the car is shut:
## it starts early enough to be over when the doors open (IN_THE_CAR, _in_time), or another ride line is said instead.
const MOVED := {"board_5": "ride"}
const IN_THE_CAR := ["board_5"]
## The car's ride down, ms (sim/run.gd RIDE_TIME): its doors are shut at least this long.
const CAR_SHUT_MS := 6000
var _doors_due := -1
## "Call any time" and "press the button": never where the call is locked (the floor quota, or the Reactor's power).
const CALL_ANY_TIME := ["left_1", "left_5"]

## VC2, the hush (net/host.gd HUSH_EVERY): on the host's "crewNoisy", a hushable line (priority 3 or lower, not a
## hint, not danger, not the Ward's lift, not the slip, resume or tape, not during a count, at least HUSH_INTO_MS
## into it) stops; a hush caption shows for HUSH_MS in silence (no recording yet: the lines to record are in the VC2
## ticket); then the same line starts again from its beginning. At most once a line and once every HUSH_GAP_MS.
const HUSH_INTO_MS := 500
const HUSH_MS := 1800
const HUSH_GAP_MS := 60000
const HUSH_NEVER := ["slip", "resume", "tape"]
## In the order of the recordings hush_1 to hush_3 (assets_src/voice/lines.json).
const HUSH_CAPTIONS := ["AHEM. THANK YOU. AS I WAS SAYING.", "AHEM. THE COMPANY IS SPEAKING.", "AHEM. THANK YOU, COLLEAGUES."]
const DealRules = preload("res://sim/deal.gd")
var hushes := 0
var _hush_until := -1
var _last_hush := -1

## ES1a: the voice the next line is read in: the player's own ANNOUNCER VOICE (client/voice_pref.gd sets it; Brian
## for a player who never chose). A line it has no recording of is read in the first manifest voice that has one
## (voice_path), so the Bella-only tape and the Ward's lift lines still play.
var voice := "brian"
const VOICE_DIR := "res://assets/voice"
## The manifest's voices in its order (use_manifest), the fallbacks for a line the chosen voice lacks.
var voice_ids: Array = ["bella"]
var lines := {}          # id -> {moment, plain}
var by_moment := {}      # moment -> [ids]
var priority := {}       # moment -> int
var decks := {}
var last_of := {}
var queue: Array = []    # [{id, moment, priority, expires, hint, caption2}]
var current := {}
var subtitle := ""
var history: Array = []  # [{id, moment, at, end, hint}]
var blackout_on := false
var player: AudioStreamPlayer
var _gap_until := 0
var _rng := RandomNumberGenerator.new()
## The count's lines: the caption shown (and until when, ms), the two players, and what was said
## ({line, text, at, id}: tests).
var caption := ""
var caption_until := 0
var count_player: AudioStreamPlayer
var number_player: AudioStreamPlayer
var said_count: Array = []
var _search_caption_until := 0
var _search_caption := ""
var _search_followups: Array[Callable] = []
var _search_quota := {}
## The latest Playroom floor quota is met and the car can still be called.
var playroom_call_ready := false
## The newest world on this screen (client/main.gd sets it before on_events): the Tenant's line only for the floor
## shown, never beside the Ward's or the Reactor's clock (TenantClock.arrived_here). Null: no such check (tests).
var tenant_latest: Variant = null
## The late floor shown ("ward", "reactor" or ""; client/main.gd sets it from the snapshot's blocks each frame): the
## Ward's and the Reactor's plan may carry another place's name.
var late_floor := ""
## WC1: the Ward's lift is called from its station (net/host_rules.gd ward_call; client/main.gd sets it from the Ward's
## block): every floor's call lines are true there again ("you may now call the car", "CALL READY").
var ward_called := false
## The ride-up reel or the prison's cassette is playing on this screen (client/main.gd, each frame): chatter waits.
var hold_chatter := false
## BC2: a danger beside this player gives its warning by sound (client/dangers/dangers_view.gd warning): no line of any
## kind starts, and one being said stops and is said again afterwards.
var hold_all := false
## PO1: something is on its way to this player and its warning comes any moment (client/main.gd charge_near): no chatter
## begins, by voice or as a dealt line; its life stands still. What is being said fades (_turn_step), and HOLD_EXEMPT starts.
var hold_start := false
## PO2: this player works something by hand, or stands before a thing of the floor's open job (client/main.gd, each frame;
## client/hint_cues.gd at_a_job): the lines of WAITS_FOR_JOB begin only JOB_AFTER_MS after that, so that the stamp is heard.
## client/hint_cues.gd asks for them then, if what they are about is before the player still.
const WAITS_FOR_JOB: Array[String] = ["hint_hide"]

## LISTEN1: on the Clinic the one soft creak of a trolley that stands (client/trolley_sound.gd stand()) is the first warning
## of it, and "Listen. Something on this floor has started to move." (LISTEN) was said over it. While a creak is to come soon, and
## until it has rung out, that hint waits in the queue: other lines may go first, and a line being said is never cut. It
## waits no longer than a hint lives (client/hints.gd LIFE_MS; a creak that rings then may ring out), and is left out if
## somebody is caught meanwhile, or if the player hears one roll or first sees one from close by while it waits and it has
## waited LISTEN_NEWS_MS (sooner, it is still news): not started, so not heard, and it may come at the next trigger.
## With two Orderlies all of this is of either: one met before the hint came is no news, and the other's creak is awaited.
const LISTEN := "hint_listen"
const LISTEN_PLACE := "clinic"
## After the creak it may wait this long for its turn.
const LISTEN_TURN_MS := 1000
const LISTEN_NEWS_MS := 1000
var creak_coming := false
var creak_rings := false
var creak_past := false
## How many of them this player has first seen from close by.
var creak_seen := 0

## This frame's trolleys (client/main.gd): `wheels` those of the Orderlies drawn, `at_me`: one of them is at somebody.
func trolleys(wheels: Array, at_me: bool) -> void:
	creak_coming = wheels.any(func(w: RefCounted) -> bool: return w.coming)
	creak_rings = wheels.any(func(w: RefCounted) -> bool: return w.rings())
	creak_past = at_me or wheels.any(func(w: RefCounted) -> bool: return w.level > 0.0)
	creak_seen = wheels.filter(func(w: RefCounted) -> bool: return w.seen_close).size()

func _listen_waits(moment: String) -> bool:
	return moment == LISTEN and place == LISTEN_PLACE and (creak_coming or creak_rings)

func _listen_step(now: int) -> void:
	if place != LISTEN_PLACE:
		return
	for q: Dictionary in queue:
		if str(q.moment) != LISTEN:
			continue
		if not q.has("until"):
			q["until"] = int(q.expires)
		if creak_coming and not q.has("waits_from"):
			q["waits_from"] = now
			q["seen"] = creak_seen
		if q.has("waits_from") and (creak_past or creak_seen > int(q["seen"])):
			q["known"] = true
		if creak_rings:
			q["expires"] = maxi(int(q.expires), now + LISTEN_TURN_MS)
		elif creak_coming and now >= int(q["until"]):
			q["expires"] = now   # the other one's creak is not awaited beyond that
	_listen_drop(now, true)

## The hint that has waited for a creak has nothing left to tell (`known`: only if the player knows of one of them by now).
func _listen_drop(now: int, known := false) -> void:
	var told := func(q: Dictionary) -> bool:
		return str(q.moment) == LISTEN and q.has("waits_from") and (not known or q.has("known") and now - int(q["waits_from"]) >= LISTEN_NEWS_MS)
	for q: Dictionary in queue.filter(told):
		_log({"what": "left out", "id": q.id, "moment": q.moment, "at": now})
	queue = queue.filter(func(q: Dictionary) -> bool: return not told.call(q))
const JOB_AFTER_MS := 1500
var at_a_job := false
## PO2: this player sits in a hide that is furniture (client/hint_cues.gd): only then is "we do not pay for furniture" dealt.
var in_furniture := false
var _job_until := -1

func job_holds() -> bool:
	return at_a_job or _ms() < _job_until
## AV7A: after such a hold only the HOLD_EXEMPT moments may start for CALM_MS; everything else waits, its life standing
## still, so that no old line comes back over a strike. And for a player who is down, taken or out by then (me_down) the
## lines the hold broke off are dropped, not repeated, and the rest wait until CALM_MS after the catch's scene (catch_on)
## is over. Both are set by client/main.gd with hold_all, each frame. The same goes for the captions (_hold_step).
const CALM_MS := 4000
var me_down := false
var catch_on := false
var _holding := false
var _hold_ms := 0
var _calm_until := -1
## A caption with no voice (not the count's, which is said): it waits like a line; and whether a hold broke it off.
var _caption_mute := false
var _caption_cut := ""
var _deal_cut := ""
const BRIEF_MS := 8000
const BRIEF_AFTER_MS := 900
var _brief := ""
var _brief_until := -1
var _silent_since := -1
## The floor quota still locks the call (from on_events' quota block).
var call_locked := false
var _held_last := -1
## The places arrived at today (hint_reroll only on a place met before today).
var _places_today := {}

## The hints' gate (client/hints.gd) and what it needs from the game: this screen's player id, the place
## of the floor ("clinic", "annex", "playroom", "prison"), whether the run has days, and the Playroom
## count as this screen has it ({phase, left, len, last}: set by main.gd each frame).
var hints := Hints.new()
var my_id := ""
var place := ""
var days_on := false
## The run has the day quota's lock (the day block carries earned; set by main.gd each frame): the monitor shows the day.
var day_lock_on := false
var count_ctx := {}
## WR2: the count's number stands on the screen (client/hide_view.gd): the voice's is not written a second time.
var number_shown := false
## Save the player's hint record (off under automation and in tests).
var persist := true
## Tests: a clock (ms) in place of the engine's, and no audio: a line "plays" for its estimated length.
var clock_ms := -1
var fake := false
var _fake_until := {"main": 0, "count": 0, "number": 0, "clip": 0}
## Tests: every hint asked for, started, cut or expired [{what, id, moment, at, busy}].
var hint_log: Array = []
## Tests: every line asked for with request() [{moment, id, at, place}].
var request_log: Array = []
## Hints and lines due later [{at, id, unless}] and hints waiting for a count line to end [{id, delay}].
var _later: Array = []
var _after_count: Array = []
# What the hints' triggers remember: days since the night began, rides down this night, whether it began on the
# practice floor, an Annex seen tonight, marks placed this floor, someone in bed since home, a wipe today and
# whether it took an upgrade.
var _day_n := 0
var _rides := 0
var _practice := false
var _annex_seen := false
var _marks_floor := 0
var _bed_seen := false
var _wiped_day := false
var _day_took := false
## FT1: what this screen's snapshot says (see()): BANK would take the crew home, the windows that sell and the ones that
## train are open, and a crewmate is on their feet.
var bank_open := false
var shop_open := false
var skills_open := false
var friend_up := true
## The first floor's Tenant line, waiting for the job line: its minutes (-1: none waiting).
var _tenant_after_job := -1
## Tests: the Tenant clock's lines are "recorded" in a fake announcer too (they take their turn in the queue).
var fake_beats := false

func _ready() -> void:
	_rng.randomize()
	player = AudioStreamPlayer.new()
	player.bus = "Voice"
	# -5 dB: in the browser the Voice bus's compressor does not apply, and at -1 the lines clipped.
	player.volume_db = -5.0
	add_child(player)
	player.finished.connect(_on_finished)
	count_player = AudioStreamPlayer.new()
	count_player.bus = "Voice"
	count_player.volume_db = -5.0
	add_child(count_player)
	number_player = AudioStreamPlayer.new()
	number_player.bus = "Voice"
	number_player.volume_db = -5.0
	add_child(number_player)
	clip_player = AudioStreamPlayer.new()
	clip_player.bus = "Voice"
	clip_player.volume_db = -5.0
	add_child(clip_player)
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/voice/manifest.json"))
	if m is Dictionary:
		use_manifest(m)
	_load()

## The manifest's moments and lines (res://assets/voice/manifest.json; tests pass it in).
func use_manifest(m: Dictionary) -> void:
	var ids: Array = []
	for v: Variant in m.get("voices", []):
		if v is Dictionary and str(v.get("id", "")) != "":
			ids.append(str(v["id"]))
	if not ids.is_empty():
		voice_ids = ids
	for mo: String in m.moments:
		priority[mo] = int(m.moments[mo].priority)
	for l: Dictionary in m.lines:
		if MOVED.has(l.id):
			l["moment"] = MOVED[l.id]
		lines[l.id] = l
		if not by_moment.has(l.moment):
			by_moment[l.moment] = []
		by_moment[l.moment].append(l.id)

## ES1a: line `id`'s recording under `dir` (<dir>/<voice>/<id>.mp3) in the chosen voice, or in the first manifest
## voice that has it when the chosen one does not (the Bella-only tape, the Ward's Bella-only lift lines); the chosen
## voice's path when none has it (a caption only, as before).
func voice_path(id: String, dir: String = VOICE_DIR) -> String:
	var mine := "%s/%s/%s.mp3" % [dir, voice, id]
	if ResourceLoader.exists(mine):
		return mine
	for v: Variant in voice_ids:
		var other := "%s/%s/%s.mp3" % [dir, str(v), id]
		if ResourceLoader.exists(other):
			return other
	return mine

func _log(d: Dictionary) -> void:
	hint_log.append(d)
	if hint_log.size() > 600:
		hint_log = hint_log.slice(hint_log.size() - 400)

func _ms() -> int:
	return clock_ms if clock_ms >= 0 else Time.get_ticks_msec()

## POL3: no new line starts for `ms` (a line already being said goes on): the lift terminal's chime or settle sound is
## heard on its own, and the line after it in the clear (client/terminal_view.gd SOUND_SECS).
func hold_lines(ms: int) -> void:
	_gap_until = maxi(_gap_until, _ms() + maxi(ms, 0))

## FT1: takes from this frame's snapshot what the lines above need to be true (client/main.gd, before on_events).
func see(s: Dictionary) -> void:
	var lock: Variant = DayCaption.lock_of(s.get("day"))
	bank_open = lock == null or not bool((lock as Dictionary).get("locked", false))
	var shop: Variant = s.get("shop")
	shop_open = shop is Dictionary and float((shop as Dictionary).get("wake", -1.0)) < 0.0   # shut in the morning
	skills_open = s.get("skills") != null
	friend_up = (s.get("others", []) as Array).any(func(o: Dictionary) -> bool:
		return str(o.get("status", "")) == "ok" and bool(o.get("active", true)))

## A run begins (a new night), or a new day's morning (new_night false): the boarding line.
func start_run(new_night := true, night_key := "") -> void:
	# FT1: a night with no practice floor opens on its first floor before the welcome: the job line follows the welcome,
	# it is not lost to the clearing below.
	var job := new_night and queue.any(func(q: Dictionary) -> bool: return str(q.moment) == "hint_job")
	queue.clear()
	_later.clear()
	_after_count.clear()
	_holding = false
	_calm_until = -1
	blackout_on = false
	var now := _ms()
	if new_night:
		hints.new_night(night_key if night_key != "" else "%d-%d" % [int(Time.get_unix_time_from_system()), _rng.randi() % 100000], now)
		_day_n = 0
		_rides = 0
		_practice = false
		_annex_seen = false
	else:
		hints.new_day(now)
		_day_n += 1
	_marks_floor = 0
	_tenant_after_job = -1
	_wiped_day = false
	_day_took = false
	_places_today = {}
	_down.clear()
	_ward_hung = 0
	_ward_alone.clear()
	_ward_stop_said.clear()
	request("board", EXPIRE_BOARD_MS)
	if job:
		hint("hint_job", JOB_WAIT_MS)

## POL-C: drops every queued line of `moments`, and cuts the one being said when it is one of them and in STALE_CUT
## (or `cut_all`). A hint cut this way is given back to the gate (it was not heard).
func drop_stale(moments: Array, cut_all := false) -> void:
	queue = queue.filter(func(q: Dictionary) -> bool: return not moments.has(str(q.moment)))
	var mo := str(current.get("moment", ""))
	if mo != "" and moments.has(mo) and (cut_all or STALE_CUT.has(mo) or DANGER.has(mo) or mo.begins_with("ward_") or TENANT_BEATS.has(mo)):
		_cut()

## POL-C: player `pid` is no longer down (healed, or out): my own down hint goes when it is me; the crew's when nobody
## but me is still down.
func _drop_stale_downs(pid: String) -> void:
	_down.erase(pid)
	var drop: Array = []
	if pid == my_id:
		drop.append("hint_down_you")
	if not _down.keys().any(func(k: Variant) -> bool: return str(k) != my_id):
		drop.append("hint_down_crew")
	if not drop.is_empty():
		drop_stale(drop)

func _is_beat_caption(text: String) -> bool:
	if text == "":
		return false
	for mo: String in TENANT_BEAT_LINES:
		for o: Array in TENANT_BEAT_LINES[mo]:
			var parts := str(o[1]).split("{m}")
			if text.begins_with(parts[0]) and text.ends_with(parts[parts.size() - 1]):
				return true
	return false

## The run's events from a frame.
func on_events(events: Array, first_depth := 1, floor_quota: Variant = null) -> void:
	var now := _ms()
	if place == PRACTICE:
		_practice = true
	var wiped := false
	# Down first, then out: a catch that puts its player down is not yet a loss (a crewmate may get them
	# up), so the "taken" line waits for the "out".
	var downed := {}
	# The day lock (FD3): a refused BANK's line stands in for the ride line of the same bell.
	var refused := false
	# The day quota met (FD3) says more than the floor's quota line of the same tick: it stands in for it.
	var day_met_ticks := {}
	var floor_met_ticks := {}
	call_locked = floor_quota is Dictionary and int((floor_quota as Dictionary).get("needed", 0)) > 0 and not FloorQuota.floor_met(floor_quota)
	# PT4-LIFT: a card dealt on this ride: its reading stands in for the ride's line and is said first.
	var dealt := false
	for e: Dictionary in events:
		if e.type == "wiped":
			wiped = true
		elif e.type == "downed":
			downed[str(e.get("playerId", ""))] = true
		elif e.type == "bankRefused":
			refused = true
		elif e.type == "dayMet":
			day_met_ticks[e.get("t", 0.0)] = true
		elif e.type == "quotaMet":
			floor_met_ticks[e.get("t", 0.0)] = e
		elif e.type == "dealOffered":
			dealt = true
	if dealt:
		_deal_wait_until = now + DEAL_WAIT_MS
	for e: Dictionary in events:
		if STALE_ON.has(str(e.type)):
			drop_stale(STALE_ON[str(e.type)])
		match str(e.type):
			"crewNoisy":
				hush()
			"doorsOpened":
				_doors_due = -1
				if IN_THE_CAR.has(str(current.get("id", ""))):
					_cut()
				queue = queue.filter(func(q: Dictionary) -> bool: return not IN_THE_CAR.has(str(q.id)))
				if e.reason == "arrival":
					_arrival(int(e.depth), first_depth, now)
			"rodeDown", "rodeUp":
				_new_floor()
			"carLeft":
				if e.reason != "unloaded" and e.reason != "empty":
					# FT1: the crew has left the floor: the line about marking it is past, and would hold back the next.
					_later = _later.filter(func(l: Dictionary) -> bool: return str(l.get("unless", "")) != "marks")
				if e.reason == "unloaded" or e.reason == "empty":
					request("left")
				elif e.reason == "ride" and not refused:
					_doors_due = now + CAR_SHUT_MS
					# The night's first ride down of its first day (with the day quota on the monitor): hint_day
					# in place of the ride line; refused, the ride line plays. FT1: the practice car's ride is not
					# one, and after a practice floor the day line stays unsaid (the monitor shows it).
					if place != PRACTICE:
						_rides += 1
					if not (day_lock_on and not _practice and _day_n == 0 and _rides == 1 and hint("hint_day")) and not dealt:
						request("ride")
			"bankRefused":
				# The vote said BANK, the day is not paid: the car goes down anyway, and says so. The line
				# carries no numbers; the caption under it does.
				request("bank_refused", EXPIRE_LONG_MS, DayCaption.caption(e))
			"dayMet":
				var matching: Variant = floor_met_ticks.get(e.get("t", 0.0))
				if not day_lock_on or (late_floor == "ward" and not ward_called):
					# The Ward's lift comes on its clock: no "CALL READY" and no call still needed under the day's line.
					request("day_met", EXPIRE_BOARD_MS, DayCaption.caption(e))
				elif matching is Dictionary and job_missing:
					# EV1: no car comes yet, so not the line that says BANK and DOWN are open. Both sums stand in the corner.
					request("day_met", EXPIRE_BOARD_MS, JOB_OPEN, "day_met_3")
				elif matching is Dictionary:
					request("day_met", EXPIRE_BOARD_MS, DayCaption.caption(e) + "\n" + _floor_caption(matching), "day_met_1")
				else:
					var detail := "\nBANK UNLOCKED"
					# A newer floor event can be in the same packet as the original day unlock.
					var future_floor_met := floor_met_ticks.keys().any(func(when: Variant) -> bool: return float(when) > float(e.get("t", 0.0)))
					if future_floor_met or (floor_quota is Dictionary and not FloorQuota.floor_met(floor_quota)):
						detail += "." + FLOOR_STILL_NEEDED
					request("day_met", EXPIRE_BOARD_MS, DayCaption.caption(e) + detail, "day_met_3")
			"called":
				# On the Playroom the call starts the last count: the count's own line says so (hide_view.gd).
				if not bool(e.get("last", false)):
					request("called", EXPIRE_LONG_MS)
			"callRefused":
				# Refused for the Reactor's power, not the quota: no quota line (the panel's buzz is the answer).
				# PO1: with the pay there and the floor's job open it says so too (line_ok: only the line that is true).
				if str(e.get("reason", "")) != "power" and (not FloorQuota.floor_met(floor_quota) or job_missing):
					hint("hint_call_dead")
				elif str(e.get("reason", "")) == "power":
					no_power_said()
			"blinkStart":
				if e.blackout:
					blackout_on = true
					# AG1: nobody may have called yet. Leave the garden quiet for listening.
					if float(e.get("len", 1.0)) != 0.0:
						request("blackout")
			"carArrived":
				# FT1: BANK and DOWN are explained where there is a choice: at the first boarding with BANK open.
				if blackout_on:
					queue = queue.filter(func(q: Dictionary) -> bool: return q.moment != "blackout")
					request("lights", EXPIRE_LONG_MS)
					_boarding_hint()
				elif not _boarding_hint():
					request("arrived")
				blackout_on = false
			"banked":
				request("banked", EXPIRE_LONG_MS)
			"wiped":
				_down.clear()
				drop_stale(["hint_down_crew", "hint_down_you", "hint_out"])
				request("wipe", EXPIRE_LONG_MS)
				if days_on:
					_wiped_day = true
			"dayEnded":
				var r: Variant = e.get("result")
				_day_took = r is Dictionary and not ((r as Dictionary).get("taken", []) as Array).is_empty()
			"caught":
				_listen_drop(now)
				# MOVE3: a fall into the Ward's web ("fall") is no resident's catch: no "taken" line for it.
				if not wiped and not downed.has(str(e.get("playerId", ""))) and e.get("fall", false) != true:
					request("taken")
			"downed":
				_listen_drop(now)
				_down[str(e.get("playerId", ""))] = str(e.get("by", ""))
				# FT1: my own line asks for a friend: only while one is on their feet.
				if str(e.get("playerId", "")) != my_id:
					hint("hint_down_crew")
				elif friend_up:
					hint("hint_down_you")
			"healed":
				_drop_stale_downs(str(e.get("playerId", "")))
			"out":
				var by := str(_down.get(str(e.get("playerId", "")), ""))
				_drop_stale_downs(str(e.get("playerId", "")))
				if not wiped:
					# A danger's down (a fall, a hang): no line that says a resident found them.
					_taken_not_staff = by == "danger"
					request("taken")
					_taken_not_staff = false
					hint("hint_out")
			"startedHunting":
				hint("hint_listen")
			"markPlaced":
				_marks_floor += 1
			"bed":
				if bool(e.get("inBed", false)):
					_bed_seen = true
			"tenantArrived":
				if tenant_latest == null or TenantClock.arrived_here(e, tenant_latest):
					# "The Tenant arrives in one minute" is past once it has arrived.
					drop_stale(TENANT_BEATS)
					if _is_beat_caption(caption):
						caption_until = 0
					var mo := "tenant_met" if bool(e.get("quotaMet", false)) else "tenant"
					_later.append({"at": now + TENANT_DELAY_MS, "id": mo, "unless": "keep", "expire": EXPIRE_LONG_MS})
			"quotaMet":
				queue = queue.filter(func(q: Dictionary) -> bool: return q.moment != "hint_call_dead")
				if str(current.get("moment", "")) == "hint_call_dead":
					_cut()
				# The floor quota (North Star C9): the call button now works. Without a recording, a caption.
				if day_met_ticks.has(e.get("t", 0.0)):
					pass   # the paired day line captions both facts
				elif late_floor == "ward" and not ward_called:
					pass   # the Ward's lift comes on its clock: "you may now call the car" would be false
				elif job_missing:
					deal_say(_floor_caption(e, true))   # BC1: the pay alone does not bring the car yet
				elif by_moment.has("quota"):
					request("quota", EXPIRE_LONG_MS, _floor_caption(e) if day_lock_on else "")
				else:
					caption = QUOTA_CAPTION
					caption_until = now + EXPIRE_MS
					_caption_mute = true

## FT1: the car is here: the BANK and DOWN line while BANK is open, else the one about boarding; false when neither may.
func _boarding_hint() -> bool:
	if not ((bank_open and hint("hint_vote")) or hint("hint_board")):
		return false
	for q: Dictionary in queue:
		if BOARDING.has(str(q.moment)):
			q["expires"] = maxi(int(q.expires), _ms() + BOARD_WAIT_MS)
	return true

const JOB_OPEN := "THE REQUIRED JOB IS NOT DONE."

static func _floor_caption(e: Dictionary, job := false) -> String:
	return "FLOOR RECORDED %d OF %d. %s" % [int(e.get("earned", 0)), int(e.get("needed", 0)), JOB_OPEN if job else "CALL READY."]

## BC1: whether the floor's required job still keeps the car away (client/main.gd sets it from the newest snapshot).
var job_missing := false

## What every job's last line ends with (client/job_view.gd SAID); each of the quota's own lines says it already.
const MAY_CALL := " The car may be called."

## BC1: the job done with the pay met already: now the quota's own line is true, so it is said, with `text` under it (EV1: without
## saying a second time that the car may be called).
func job_done_said(text: String) -> void:
	drop_stale(["hint_call_dead"])   # PO1: nothing is owed any more
	if by_moment.has("quota"):
		request("quota", EXPIRE_LONG_MS, text.trim_suffix(MAY_CALL))
	else:
		deal_say(text)

## The doors open on arrival at `depth` (0: home in the prison).
func _arrival(depth: int, first_depth: int, now: int) -> void:
	if depth == 0:
		if place == PRACTICE:
			return   # FT1: not home, though it is numbered as home is
		# Home. After a wipe that took an upgrade, "nobody came back" (true only then).
		if _wiped_day and _day_took:
			request("day_wiped", EXPIRE_LONG_MS)
		_wiped_day = false
		_day_took = false
		_bed_seen = false
		if shop_open:
			hint("hint_home", HOME_WAIT_MS)
		later("hint_bed", 30000, "bed")
		return
	# "You may recognise the staff here" only on a place already met today (the Arboretum, the Ward and the Reactor
	# are new the first time; with cycles, floor 8 on is a place met before).
	var where := _where()
	var met_before := _places_today.has(where)
	_places_today[where] = true
	if depth > first_depth:
		var asked := false
		if place == "playroom":
			asked = hint("hint_play_arrive")
		elif depth == 3:
			asked = hint("hint_new_floor")
		elif depth >= 5:
			asked = hint("hint_reroll" if met_before else "hint_new_floor")
		if not asked:
			request("doors")
	if depth == first_depth and _day_n == 0:
		# FT1: the job first, whatever the practice floor said just before; the Tenant's line waits for it.
		if _practice:
			hints.forget_gap()
		hint("hint_job", JOB_WAIT_MS)
	if place == "annex" and not _annex_seen:
		_annex_seen = true
		later("hint_marks", 75000, "marks")

func _new_floor() -> void:
	_clear_search_handoff()
	if bool(current.get("after_search", false)):
		_cut()
	queue = queue.filter(func(q: Dictionary) -> bool: return not bool(q.get("after_search", false)))
	# POL-C: the floor left behind: its downs, its clock, its quota and its lift are not this floor's.
	_down.clear()
	_ward_hung = 0
	_ward_alone.clear()
	_ward_stop_said.clear()
	var ward_lines: Array = WARD_LINES.keys()
	drop_stale(FLOOR_BOUND + ward_lines, true)
	hints.new_floor()
	_tenant_after_job = -1
	_marks_floor = 0
	_later = _later.filter(func(l: Dictionary) -> bool: return str(l.get("unless", "")) == "keep")
	_after_count.clear()

## Asks for hint `id` (client/hints.gd TABLE) through the gate: queued, or refused (false). A refused
## hint is not heard and may be asked for again at its next trigger. `wait_ms` (FT1): it may wait in the queue this
## long, and the gate's spacing does not refuse it (checked again when it starts, as a danger hint's).
func hint(id: String, wait_ms := 0) -> bool:
	var now := _ms()
	var why := hints.may_request(id, now, place)
	# A danger hint is queued over the gate's spacing (checked again when it starts: it waits, it is not lost).
	if (DANGER.has(id) and why == "spacing") or (wait_ms > 0 and why in ["spacing", "run start"]):
		why = ""
	if why == "" and not by_moment.has(id):
		why = "no recording"
	if why != "":
		_log({"what": "refused", "id": "", "moment": id, "at": now, "why": why})
		return false
	var line := _deal(id)
	if line == "":
		return false
	queue = queue.filter(func(q: Dictionary) -> bool: return q.moment != id)
	queue.append({"id": line, "moment": id, "priority": Hints.priority(id), "expires": now + maxi(wait_ms, DANGER_LIFE_MS if DANGER.has(id) else Hints.life_ms(id)), "hint": true})
	_sort_queue()
	_log({"what": "requested", "id": line, "moment": id, "at": now, "place": place})
	if Hints.test_break == "heard_on_request":
		hints.started(id, now)
	return true

## Asks for hint `id` (or a moment) `delay_ms` from now. `unless`: "marks" (skipped once the crew has
## placed a mark this floor), "bed" (skipped once anyone has climbed into bed, or away from the prison).
func later(id: String, delay_ms: int, unless := "") -> void:
	_later.append({"at": _ms() + delay_ms, "id": id, "unless": unless})

## One of the count's lines: `line` is a key of CountLines.LINES ("hide", "search", "found", "done",
## "last_called"), or "number" with `number` the seconds left; `text` the caption. The recording plays
## when there is one (for a number, only the numbers recorded).
## The Minder's grab outside a count (T15m: a "found" event with cause "grab"): a line of its own, not "Found
## you". One of the moment "grab"'s lines is dealt per grab, never the same twice running; the caption is the
## line, and it plays on the count's player. Returns the line's id ("" when none is recorded).
func say_grab(ms: int, mine := false) -> String:
	var id := _deal("grab")
	if id == "":
		return ""
	last_of["grab"] = id
	var say := say_count.bind("grab", str(lines[id].plain), maxi(ms, _said_ms(id)), -1, 0, id)
	if mine and friend_up and (_smile_ms >= 0 or _smile_gone < 0 or _ms() - _smile_gone > SMILE_GONE_MS):
		_after_smile = say
		_smile_by = _ms() + SMILE_COMES_MS
		_smile_frames = SMILE_COMES_FRAMES
	else:
		say.call()
	return id

## MP1c: with a friend still up the smile gives way to that friend's view: what the Minder says then starts with that
## view, voice and caption together, and the caption stands to the last word. Alone, and for everybody he does not take
## (`mine` false), it is said at once. If no smile comes within SMILE_COMES_MS (and as many frames as that is at the least:
## one long frame is no wait) it is said without one; if the host's word comes when the smile is over, at once.
## The welcome (start_run) comes two seconds after the car, whatever is on the screen: it does not take this line away.
## Only another run does (client/main.gd, drop_grab).
const SMILE_COMES_MS := 500
const SMILE_COMES_FRAMES := 5
const SMILE_GONE_MS := 3000
var _after_smile := Callable()
var _smile_by := 0
var _smile_frames := 0
var _smile_gone := -1

func drop_grab() -> void:
	_after_smile = Callable()
	_smile_ms = -1
	_smile_gone = -1

func _search_protected(now: int) -> bool:
	return place == "playroom" and _search_caption_until > 0 and (now < _search_caption_until or _busy("count"))

func _keep_quota_for_search(q: Dictionary) -> void:
	if q.get("moment") == "quota" and not bool(q.get("after_search", false)):
		_search_quota = q.duplicate()

func _hold_search_company() -> void:
	for q: Dictionary in queue:
		_keep_quota_for_search(q)
	queue = queue.filter(func(q: Dictionary) -> bool: return not SEARCH_TRANSIENT.has(q.moment))

func _clear_search_handoff() -> void:
	if _search_caption_until > 0:
		if not fake and count_player != null:
			count_player.stop()
		_fake_until["count"] = 0
		caption_until = 0
	_search_caption_until = 0
	_search_caption = ""
	_search_followups.clear()
	_search_quota = {}

func _playroom_quota_current() -> bool:
	return place == "playroom" and playroom_call_ready and count_ctx.get("phase") == "seek"

func say_count(line: String, text: String, ms: int, number := -1, length := 0, line_id := "") -> void:
	var now := _ms()
	if _search_protected(now):
		# The last number must never talk over the next phase. Catch speech waits; its sting is immediate.
		if line not in ["number", "search"]:
			_search_followups.append(say_count.bind(line, text, ms, number, length, line_id))
		return
	if line == "search" and place == "playroom":
		_search_caption_until = now + ms
		_search_caption = text
		_keep_quota_for_search(current)
		_cut()
		_hold_search_company()
		if not fake and number_player != null:
			number_player.stop()
		_fake_until["number"] = 0
	if line != "number" or not number_shown:
		caption = text
		caption_until = now + ms
		_caption_mute = false
	var id := line_id
	if id != "":
		pass
	elif line == "number":
		id = CountLines.number_line(number, length)
	else:
		id = str(CountLines.LINES.get(line, ""))
	# "voiced": whether its recording was started (a number is not voiced over another voice: see below).
	var said := {"line": line, "text": text, "at": now, "id": id, "voiced": false}
	said_count.append(said)
	if said_count.size() > 80:
		said_count.pop_front()
	# The Playroom's hints wait for these lines to end: "Hide." (a provoked count), "Coming, ready or
	# not!" (the search). (MP1d: after "All done!" nothing is said any more.)
	match line:
		"hide":
			hints.new_count()
			_after_count.append({"id": "hint_play_instruments", "delay": 0})
		"search":
			_after_count.append({"id": "hint_play_no_run", "delay": 0})
	if id == "":
		return
	var which := "number" if line == "number" else "count"
	# PT4-LIFT: one voice at a time. A number is not voiced over another voice (its caption shows, the bell keeps the
	# beat): it is never said late, so a number that meets a line is dropped, not delayed. A count line stops every
	# other voice, and a queued line it stops is said again from its start once the count's voice is done.
	if which == "number" and (_busy("main") or _busy("count") or _busy("clip")):
		return
	if which == "count":
		_quiet_for_count()
	if fake:
		_fake_until[which] = now + _length_ms(id, ms)
	else:
		var path := voice_path(id)
		if not ResourceLoader.exists(path):
			return
		var p := number_player if line == "number" else count_player
		p.stop()
		p.stream = load(path)
		p.play()
	said["voiced"] = true
	# A count line stops a low hint mid-word (priority 1 or 2), like any other urgent line.
	if bool(current.get("hint", false)) and int(current.get("priority", 1)) <= 2:
		_cut()

## PT4-LIFT: a count line is about to speak: the number, a clip and the queue's line stop. The queue's line (not a hint:
## a hint stopped is given back, as before) goes back to the queue's front to be said again from its start.
func _quiet_for_count() -> void:
	if not fake and number_player != null:
		number_player.stop()
	_fake_until["number"] = 0
	if not fake and clip_player != null:
		clip_player.stop()
	_fake_until["clip"] = 0
	if current.is_empty():
		return
	if bool(current.get("hint", false)):
		_cut()
		return
	var again := current.duplicate()
	again.erase("undo")
	again["expires"] = _ms() + EXPIRE_LONG_MS
	_cut()
	queue.push_front(again)
	_sort_queue()

## ED1, the elevator deal (client/deal_view.gd): the intercom reads the card and says how it went. A line with no
## recording is a subtitle on its own for DEAL_LINE_MS (longer for a long line), one after another, under any
## recorded line that is playing. The lines to record are the ticket's (sim/deal.gd read_line, outcome_line).
##
## PT4-LIFT, one voice at a time (the owner's playtest: "the challenge played in the elevator has two voices playing
## over it"). The deal's recorded lines and the Reactor's no-power line played on their own player, beside whatever
## the queue was saying (the ride's "Going down!" started on the same frame as the card's reading). Now:
##  - every recorded line goes through the one queue (deal_say queues it; the caption keeps the carrier's name), so
##    it waits for the line before it and nothing starts over it;
##  - nothing in the queue starts while the count's line, its number or a clip (the hush) is still speaking;
##  - a count line (time-locked to the Minder's count) stops whatever else is speaking: a queued line it stops is said
##    again from its start afterwards, a hint is given back (it never cuts in the old rules' sense: it is heard
##    later or not at all); a number is not voiced over a count line still speaking (its caption still shows);
##  - the card's reading stands in for the ride's line ("rodeDown" with a card: the dealOffered event), and for
##    DEAL_WAIT_MS after a card is dealt nothing else starts, so the reading is the first thing said in the car.
const DEAL_LINE_MS := 4500
const DEAL_LIFE_MS := 20000
const DEAL_WAIT_MS := 1500
var _deal_wait_until := -1
var _deal_lines: Array[String] = []
var _deal_ids: Array[String] = []
var _deal_caption := ""
var _deal_id := ""
var _deal_until := 0
## Recorded clips played on their own player (the deal's lines, the Reactor's no-power line, the hush): {id, path,
## found, at}. A clip whose file is missing is a caption only (tests read this).
var clip_player: AudioStreamPlayer
var clips: Array = []
const DEAL_FACES: Array[StringName] = [&"hazard", &"squeak", &"torch", &"second", &"dark_pay", &"dark", &"express", &"express_awake"]
const DEAL_CARDS: Array[StringName] = [&"squeak", &"torch", &"second", &"dark", &"express"]
const NO_POWER_GAP_MS := 8000
var _last_no_power := -100000

## The recorded line's id for one of the deal's spoken lines (sim/deal.gd), "" when none is recorded. A line with the
## carrier's name matches around the name: the recording never says it, the caption keeps it.
static func deal_line_id(text: String) -> String:
	for card in DEAL_CARDS:
		if DealRules.read_line(card) == text:
			return "deal_offer_%s" % card
	for face in DEAL_FACES:
		var tpl := DealRules.outcome_line(face, "\u0001")
		var parts := tpl.split("\u0001")
		if parts.size() == 2:
			if text.begins_with(parts[0]) and text.ends_with(parts[1]) and text.length() > parts[0].length() + parts[1].length():
				return "deal_out_%s" % face
		elif tpl == text:
			return "deal_out_%s" % face
	if text == DealRules.passed_line():
		return "deal_passed"
	if text == DealRules.double_line():
		return "deal_double"
	return ""

## K2X: the card's reading is closed with its offer (only the lift terminal calls it, client/main.gd, when the panel's
## card is decided or the panel closes): a reading still queued is dropped and one being said is cut, so its caption
## never stays up beside the card's answer.
func drop_deal_offer() -> void:
	var mos: Array = []
	for card in DEAL_CARDS:
		var id := "deal_offer_%s" % card
		mos.append(str(lines[id].get("moment", id)) if lines.has(id) else id)
	drop_stale(mos, true)
	for i in range(_deal_lines.size() - 1, -1, -1):
		if _deal_ids[i].begins_with("deal_offer_"):
			_deal_lines.remove_at(i)
			_deal_ids.remove_at(i)

func deal_say(text: String, id := "") -> void:
	if text == "":
		return
	var rid := id if id != "" else deal_line_id(text)
	# PT4-LIFT: a recorded line goes through the queue (one voice at a time), its words as the caption.
	if rid != "" and lines.has(rid):
		var now := _ms()
		var mo := str(lines[rid].get("moment", rid))
		queue.append({"id": rid, "moment": mo, "priority": int(priority.get(mo, 3)), "expires": now + DEAL_LIFE_MS, "hint": false,
			"caption": text, "clip": true})
		_sort_queue()
		_deal_wait_until = -1
		return
	_deal_lines.append(text)
	_deal_ids.append(rid)

## The Reactor's refused call for want of power (callRefused, reason "power"): said once, the panel keeps its label.
func no_power_said() -> void:
	var now := _ms()
	if now - _last_no_power < NO_POWER_GAP_MS:
		return
	_last_no_power = now
	deal_say("The car cannot be called without power. It will return when power is restored.", "reactor_no_power")

## Plays recorded clip `id` (res://assets/voice/<voice>/<id>.mp3) on its own player; returns its length in ms (0 when
## the file is missing or the announcer is a test double).
func play_clip(id: String) -> int:
	var path := voice_path(id)
	var found := ResourceLoader.exists(path)
	clips.append({"id": id, "path": path, "found": found, "at": _ms()})
	if fake:
		# Tests: a clip "plays" for about a second (one voice at a time is checked against it).
		_fake_until["clip"] = _ms() + 1200
	if fake or not found or clip_player == null:
		return 0
	var stream: AudioStream = load(path)
	clip_player.stream = stream
	clip_player.play()
	return int(stream.get_length() * 1000.0)

## The deal's line on screen now ("" for none).
func deal_shown() -> String:
	var now := _ms()
	if now >= _deal_until and not _deal_lines.is_empty() and not _calming(now) and not hold_start and not briefing():
		_deal_caption = _deal_lines.pop_front()
		var id: String = _deal_ids.pop_front()
		_deal_id = id
		_deal_cut = ""
		# PT4-LIFT: a line not in the manifest is a caption; it is voiced only when nothing else is speaking.
		var length := play_clip(id) if id != "" and not speaking() else 0
		_deal_until = now + maxi(maxi(DEAL_LINE_MS, 55 * _deal_caption.length()), length + 600)
	return _deal_caption if now < _deal_until else ""

## The subtitle to show: the announcer's own line, else the count's caption while it lasts. The deal's line goes
## under the announcer's, or in its place.
func shown(floor_quota: Variant = null) -> String:
	if _search_protected(_ms()):
		return _search_caption if _ms() < _search_caption_until else ""
	if briefing():
		return _brief
	var deal := deal_shown()
	if subtitle != "":
		var own := subtitle.trim_suffix(FLOOR_STILL_NEEDED) if FloorQuota.floor_met(floor_quota) else subtitle
		return own + ("
" + deal if deal != "" else "")
	if deal != "":
		return deal
	return caption if _ms() < caption_until and not (_caption_mute and _calming(_ms())) else ""

## Whether any voice is playing (the beds duck under it).
func speaking() -> bool:
	return _busy("main") or _busy("count") or _busy("number") or _busy("clip")

## PT4-LIFT: how many voices are speaking now (one at most: tests).
func voices() -> int:
	var n := 0
	for w: String in ["main", "count", "number", "clip"]:
		if _busy(w):
			n += 1
	return n

func _busy(which: String) -> bool:
	if fake:
		return _ms() < int(_fake_until[which]) or (which == "main" and not current.is_empty())
	match which:
		"count":
			return count_player != null and count_player.playing
		"number":
			return number_player != null and number_player.playing
		"clip":
			return clip_player != null and clip_player.playing
	return player != null and player.playing

func bell_soon() -> void:
	request("bell", 7000)

## One of the Ward's lift lines (WARD_LINES; client/ward/view.gd play_event): queued like any other line, with its
## words as the subtitle, its recording from the Ward's folder.
func ward_line(cue: String, who := "") -> void:
	# RUN1: a struggle starts: nobody can cut them down, so the line asking for it goes unsaid (and stops if it plays).
	if cue == "ward_struggle_start":
		_ward_alone[who] = true
		drop_stale(["ward_hung"])
		return
	# RUN1: a struggle stops while they still hang (a helper able again): the line may be said, once for them.
	if cue == "ward_struggle_stop":
		_ward_alone.erase(who)
		if _ward_stop_said.has(who):
			return
		_ward_stop_said[who] = true
		_ward_entry("ward_hung")
		request("ward_hung", EXPIRE_LONG_MS)
		return
	if not WARD_LINES.has(cue):
		return
	# RUN1: a hang while someone already struggles alone (nobody able): not asked either.
	if cue == "ward_hung" and not _ward_alone.is_empty():
		_ward_hung += 1
		return
	_ward_entry(cue)
	# POL-C: a later lift line makes the earlier ones false; "please cut them down" goes once nobody is on hold.
	if WARD_STALE.has(cue):
		drop_stale(WARD_STALE[cue])
	if cue == "ward_hung":
		_ward_hung += 1
	elif cue == "ward_cut":
		# RUN1: cut down or torn free: no longer struggling (a torn-free struggle ends with no stop).
		_ward_alone.erase(who)
		_ward_hung = maxi(0, _ward_hung - 1)
		if _ward_hung == 0:
			drop_stale(["ward_hung"])
	request(cue, EXPIRE_LONG_MS)

## One of the Ward's lift lines, made known to the queue (its words, its recording in the Ward's folder).
func _ward_entry(cue: String) -> void:
	if not lines.has(cue) or not lines[cue].has("path"):
		lines[cue] = {"id": cue, "moment": cue, "plain": WARD_LINES[cue], "dir": "res://assets/ward/voice", "path": voice_path(cue, "res://assets/ward/voice")}
		by_moment[cue] = [cue]
		priority[cue] = WARD_PRIORITY

## HUD1: one of the Tenant clock's moments (TENANT_BEAT_LINES); `minutes`: the floor's clock in whole minutes (the
## host's setting). Returns the words shown.
func tenant_beat(moment: String, minutes: int) -> String:
	if not TENANT_BEAT_LINES.has(moment):
		return ""
	# FT1: on the first floor the job line comes first (update() says this one after it).
	if moment == "tenant_doors" and _waiting("hint_job"):
		_tenant_after_job = minutes
		return ""
	var options: Array = TENANT_BEAT_LINES[moment]
	var pick := _rng.randi_range(0, options.size() - 1)
	if options.size() > 1 and pick == int(_tenant_beat_last.get(moment, -1)):
		pick = (pick + 1) % options.size()
	_tenant_beat_last[moment] = pick
	var id := str(options[pick][0])
	var text := str(options[pick][1]).replace("{m}", str(minutes))
	var now := _ms()
	tenant_said.append({"moment": moment, "id": id, "text": text, "at": now})
	var path := voice_path(id)
	var recorded := (fake_beats or not fake) and ResourceLoader.exists(path) and (moment != "tenant_doors" or minutes == 10)
	if recorded:
		if not lines.has(id):
			lines[id] = {"id": id, "moment": moment, "plain": text, "path": path}
		by_moment[moment] = [id]
		priority[moment] = TENANT_BEAT_PRIORITY
		request(moment, EXPIRE_LONG_MS, "", id)
	else:
		caption = text
		caption_until = now + EXPIRE_LONG_MS
		_caption_mute = true
	return text

## Whether a line of `moment` is queued or being said.
func _waiting(moment: String) -> bool:
	return str(current.get("moment", "")) == moment or queue.any(func(q: Dictionary) -> bool: return str(q.moment) == moment)

## The place for the lines a place makes wrong: the late floor shown, else the plan's place.
func _where() -> String:
	return late_floor if late_floor != "" else place

## Priority first; among equals a danger line first; then the order asked for (PT4-LIFT: the sort is not stable,
## and the card's reading must come before how it went).
var _qn := 0
func _sort_queue() -> void:
	for q: Dictionary in queue:
		if not q.has("n"):
			_qn += 1
			q["n"] = _qn
	queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.priority) != int(b.priority):
			return int(a.priority) > int(b.priority)
		var da := DANGER.has(a.moment)
		var db := DANGER.has(b.moment)
		if da != db:
			return da
		return int(a.get("n", 0)) < int(b.get("n", 0)))

## Asks for a line of `moment`. `caption2`: a second caption line under it (the waiting car's names).
func request(moment: String, expire_ms := EXPIRE_MS, caption2 := "", only_id := "") -> void:
	var id := _deal(moment) if only_id == "" else only_id
	if id == "" or (only_id != "" and not (by_moment.get(moment, []) as Array).has(only_id)):
		if only_id != "":
			caption = caption2
			caption_until = _ms() + expire_ms
			_caption_mute = true
		return
	var now := _ms()
	request_log.append({"moment": moment, "id": id, "at": now, "place": place})
	if request_log.size() > 300:
		request_log = request_log.slice(request_log.size() - 200)
	queue = queue.filter(func(q: Dictionary) -> bool: return q.moment != moment)
	if DANGER.has(moment):
		expire_ms = maxi(expire_ms, DANGER_LIFE_MS)
	queue.append({"id": id, "moment": moment, "priority": priority.get(moment, 1), "expires": now + expire_ms, "hint": false, "caption2": caption2})
	_sort_queue()
	# A more urgent line cuts a less urgent one short. Hints never cut.
	if not current.is_empty() and int(priority.get(moment, 1)) > int(current.priority) + 1:
		_cut()

## VC2: whether the playing line may be hushed now (see HUSH_INTO_MS).
func hushable() -> bool:
	var now := _ms()
	if current.is_empty() or hold_start or bool(current.get("hint", false)) or bool(current.get("hushed", false)):
		return false
	if int(current.get("priority", 1)) > 3 or DANGER.has(str(current.moment)) or HUSH_NEVER.has(str(current.moment)):
		return false
	if str(current.moment).begins_with("ward_") or _busy("count") or _busy("number"):
		return false
	if _last_hush >= 0 and now - _last_hush < HUSH_GAP_MS:
		return false
	var started := int(history[-1].get("at", now)) if not history.is_empty() else now
	return now - started >= HUSH_INTO_MS

## VC2: the crew is noisy (the host's "crewNoisy"): hush the playing line if it may be, and say it again after.
func hush() -> bool:
	if not hushable():
		return false
	var now := _ms()
	var again := current.duplicate()
	again["hushed"] = true
	again["expires"] = now + HUSH_MS + EXPIRE_LONG_MS
	_cut()
	queue.push_front(again)
	_sort_queue()
	_hush_until = now + HUSH_MS
	_last_hush = now
	# The recorded throat clear and request (hush_1 to hush_3): the silence lasts as long as it does.
	var hush_ms := play_clip("hush_%d" % (hushes % HUSH_CAPTIONS.size() + 1))
	_hush_until = now + maxi(HUSH_MS, hush_ms + 300)
	subtitle = HUSH_CAPTIONS[hushes % HUSH_CAPTIONS.size()]
	hushes += 1
	_log({"what": "hush", "id": again.id, "moment": again.moment, "at": now})
	return true

func hushing() -> bool:
	return _ms() < _hush_until

## Stops the playing line now. A hint stopped this way is not heard.
func _cut() -> void:
	if current.is_empty():
		return
	if bool(current.get("hint", false)):
		hints.cut(current.get("undo", {}))
		_log({"what": "cut", "id": current.id, "moment": current.moment, "at": _ms()})
	if not fake and player != null:
		player.stop()
	_fake_until["main"] = 0
	_on_finished()

## Whether line `id` may be dealt on this place (doors_1, slip_2: the Clinic only; arrived_5, blackout_3:
## never on the Playroom).
func line_ok(id: String) -> bool:
	# The fifth BANK refusal says only "the quota", just after floor quota let the crew call.
	if day_lock_on and id == "bank_refused_5":
		return false
	if RETIRED.has(id) or (id == "hint_hide_idle_2" and not in_furniture):
		return false
	# PO1: "works when the floor quota is met. Not before." is not all of it while the floor's job is open.
	if id == "hint_call_dead_1" and job_missing:
		return false
	# MP1d: "Creep with Control."
	if id == "hint_play_arrive_2" and not creeps_with_control():
		return false
	# FT1: it says what windows three and four do.
	if id == "hint_home_2" and not skills_open:
		return false
	var where := _where()
	if CALL_ANY_TIME.has(id) and (call_locked or where == "reactor"):
		return false
	if PLACE_ONLY.has(id) and not (PLACE_ONLY[id] as Array).has(where):
		return false
	return not (PLACE_NEVER.has(id) and (PLACE_NEVER[id] as Array).has(where))

## Whether Control is a key this player creeps with (client/main.gd _add_actions makes it one where nothing else is set).
static func creeps_with_control() -> bool:
	return not InputMap.has_action("creep") or InputMap.action_get_events("creep").any(func(e: InputEvent) -> bool:
		return e is InputEventKey and KEY_CTRL in [(e as InputEventKey).physical_keycode, (e as InputEventKey).keycode])

func _deal(moment: String) -> String:
	if not by_moment.has(moment):
		return ""
	var options: Array = by_moment[moment]
	var deck: Array = decks.get(moment, [])
	if _taken_not_staff:
		# POL-C: a danger's out. The next line of the deck that does not name the staff; the staff's line keeps its place.
		for i in deck.size():
			if not STAFF_TAKEN.has(deck[i]) and line_ok(deck[i]):
				var got: String = deck[i]
				deck.remove_at(i)
				decks[moment] = deck
				return got
		var others := options.filter(func(x: String) -> bool: return not STAFF_TAKEN.has(x) and line_ok(x))
		if others.size() > 1:
			others.erase(last_of.get(moment, ""))
		return "" if others.is_empty() else str(others[_rng.randi_range(0, others.size() - 1)])
	for _round in 2:
		if deck.is_empty():
			deck = options.filter(func(x: String) -> bool: return line_ok(x))
			for i in range(deck.size() - 1, 0, -1):
				var j := _rng.randi_range(0, i)
				var t: Variant = deck[i]
				deck[i] = deck[j]
				deck[j] = t
			# A new deck never starts with the line said last.
			if deck.size() > 1 and deck[0] == last_of.get(moment, ""):
				deck.push_back(deck.pop_front())
		while not deck.is_empty():
			var id: String = deck.pop_front()
			if line_ok(id):
				decks[moment] = deck
				return id
	decks[moment] = deck
	return ""

func _on_finished() -> void:
	if not current.is_empty() and not history.is_empty() and history[-1].get("end", -1) < 0:
		history[-1]["end"] = _ms()
	current = {}
	subtitle = ""
	_gap_until = _ms() + GAP_MS

## A test's estimate of a line's length (words at 2.5 a second, at least 1 s).
func _length_ms(id: String, fallback: int) -> int:
	if not lines.has(id):
		return fallback
	var words := str(lines[id].plain).split(" ", false).size()
	return maxi(1000, int(words * 400.0) + 400)

## AV7A: whether line `id` started now is over before the car's doors can open.
func _in_time(id: String, now: int) -> bool:
	return now + _said_ms(id) <= _doors_due

## How long line `id` is said for: its recording in this player's voice, ms (a test's estimate where nothing is played).
func _said_ms(id: String) -> int:
	var path := voice_path(id)
	var stream := load(path) as AudioStream if not fake and ResourceLoader.exists(path) else null
	return int(stream.get_length() * 1000.0) if stream != null else _length_ms(id, 0)

## AV7A: this frame the Minder's smile has the picture and no caption is drawn (client/hud.gd first_beat; client/main.gd,
## each frame before update). A caption's time stands still under it, so it is read whole right after, and no other line
## starts until the smile is over: its words would not be seen.
var _smile_ms := -1

func under_the_smile(on: bool) -> void:
	var now := _ms()
	if on:
		if _smile_ms >= 0:
			if caption_until > _smile_ms:
				caption_until += now - _smile_ms
			if _deal_until > _smile_ms:
				_deal_until += now - _smile_ms
		hold_lines(100)
	var ends := not on and _smile_ms >= 0
	_smile_ms = now if on else -1
	if ends:
		_smile_gone = now
	if not on:
		_smile_frames -= 1
	if _after_smile.is_valid() and (ends or not on and now >= _smile_by and _smile_frames <= 0):
		var say := _after_smile
		_after_smile = Callable()
		say.call()

func update() -> void:
	var now := _ms()
	_hold_step(now)
	_turn_step(now)
	if at_a_job:
		_job_until = now + JOB_AFTER_MS
	if fake and not current.is_empty() and now >= int(_fake_until["main"]):
		_on_finished()
	# What is due: hints asked for later, and hints waiting for a count line to end.
	var due: Array = []
	var keep: Array = []
	for l: Dictionary in _later:
		(due if now >= int(l.at) else keep).append(l)
	_later = keep
	for l: Dictionary in due:
		match str(l.get("unless", "")):
			"marks":
				if _marks_floor > 0:
					continue
			"bed":
				if _bed_seen or place != "prison":
					continue
				# FT1: after the line at home, not lost to the gate's spacing.
				if _waiting("hint_home") or hints.may_request(str(l.id), now, place) == "spacing":
					later(str(l.id), 1000, "bed")
					continue
		if Hints.is_hint(str(l.id)):
			hint(str(l.id))
		elif TENANT_CAPTIONS.has(str(l.id)) and not by_moment.has(str(l.id)):
			caption = TENANT_CAPTIONS[str(l.id)]
			caption_until = now + EXPIRE_LONG_MS
			_caption_mute = true
		else:
			request(str(l.id), int(l.get("expire", EXPIRE_MS)))
	if not friend_up and _waiting("hint_down_you"):
		drop_stale(["hint_down_you"])
	if _tenant_after_job >= 0 and not _waiting("hint_job"):
		var minutes := _tenant_after_job
		_tenant_after_job = -1
		tenant_beat("tenant_doors", minutes)
	if not _after_count.is_empty() and not _busy("count"):
		for a: Dictionary in _after_count:
			if a.id == "hint_play_instruments" and bool(count_ctx.get("last", false)):
				continue   # the last count is the call's, not a provoked one
			later(str(a.id), int(a.delay))
		_after_count.clear()
	_listen_step(now)
	var expired := queue.filter(func(q: Dictionary) -> bool: return q.expires <= now)
	for q: Dictionary in expired:
		if bool(q.get("hint", false)):
			_log({"what": "expired", "id": q.id, "moment": q.moment, "at": now})
	var quota_current := _playroom_quota_current()
	if bool(current.get("after_search", false)) and not quota_current:
		_cut()
	queue = queue.filter(func(q: Dictionary) -> bool: return q.expires > now and (quota_current or not bool(q.get("after_search", false))))
	if place != "playroom" and (_search_caption_until > 0 or not _search_followups.is_empty()):
		_clear_search_handoff()
	if _search_protected(now):
		_hold_search_company()
		return
	if _search_caption_until > 0:
		_search_caption_until = 0
		_search_caption = ""
		if quota_current and int(_search_quota.get("expires", 0)) > now:
			_search_quota["after_search"] = true
			queue.append(_search_quota)
			queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.priority > b.priority)
		_search_quota = {}
	if not _search_followups.is_empty():
		if not _busy("count"):
			var followup: Callable = _search_followups.pop_front()
			followup.call()
		return
	# The reel or the cassette is playing: chatter waits for it (its life stands still meanwhile), and a chatter
	# line already speaking stops and waits again. Danger lines and the wipe still speak.
	_brief_step(now)
	var held := hold_chatter or _calming(now) or briefing()
	if held or hold_start:
		if _held_last >= 0:
			for q: Dictionary in queue:
				if not _may_speak_held(str(q.moment)):
					q["expires"] = int(q.expires) + (now - _held_last)
		_held_last = now
		if held and not current.is_empty() and not _may_speak_held(str(current.moment)):
			_put_back(now, hold_all)
	else:
		_held_last = -1
	# VC2: the hush's silence: nothing starts until it is over; then its caption goes.
	if now < _hush_until:
		return
	if _hush_until >= 0 and current.is_empty() and subtitle in HUSH_CAPTIONS:
		subtitle = ""
	if not current.is_empty() or now < _gap_until or queue.is_empty():
		return
	# PT4-LIFT: one voice at a time. Nothing starts over the count's line or number or a clip; and just after a card
	# is dealt, nothing starts until its reading is queued (it is said first).
	if _busy("count") or _busy("number") or _busy("clip"):
		return
	if now < _deal_wait_until and not queue.any(func(q: Dictionary) -> bool: return bool(q.get("clip", false))):
		return
	# The first line in priority order that may start now: a hint only when nothing else is playing and
	# the count allows (client/hints.gd may_start).
	var busy := _busy("main") or _busy("count") or _busy("number")
	var pick := -1
	for i in queue.size():
		var q: Dictionary = queue[i]
		if (held or hold_start) and not _may_speak_held(str(q.moment)):
			continue
		if bool(q.get("after_search", false)) and busy:
			continue
		if WAITS_FOR_JOB.has(str(q.moment)) and job_holds():
			continue
		if _listen_waits(str(q.moment)):
			continue
		if bool(q.get("hint", false)) and hints.may_start(str(q.moment), now, place, busy, count_ctx) != "":
			continue
		pick = i
		break
	if pick < 0:
		return
	var next: Dictionary = queue[pick]
	queue.remove_at(pick)
	next.erase("held_cut")
	if IN_THE_CAR.has(str(next.id)) and not _in_time(str(next.id), now):
		if bool(next.get("hushed", false)):
			return
		next["id"] = _deal(str(next.moment))   # the deck does not hold it twice
		if str(next.id) == "" or IN_THE_CAR.has(str(next.id)):
			return
	if fake:
		_fake_until["main"] = now + _length_ms(str(next.id), 2000)
	else:
		# ES1a: the path is worked out as the line starts, so a voice chosen since it was queued reads it.
		var path := voice_path(str(next.id), str(lines.get(next.id, {}).get("dir", VOICE_DIR)))
		var stream: Resource = load(path) if ResourceLoader.exists(path) else null
		if stream == null:
			return
		player.stream = stream
		player.play()
	current = next
	if bool(next.get("hint", false)):
		current["undo"] = hints.started(str(next.moment), now) if Hints.test_break != "heard_on_request" else {}
		_log({"what": "started", "id": next.id, "moment": next.moment, "at": now, "busy": busy})
		_save()
	last_of[next.moment] = next.id
	subtitle = str(next.get("caption", lines[next.id].plain))
	if bool(next.get("clip", false)):
		var cp := voice_path(str(next.id))
		clips.append({"id": str(next.id), "path": cp, "found": ResourceLoader.exists(cp), "at": now})
	if str(next.get("caption2", "")) != "":
		subtitle += "\n" + str(next.caption2)
	history.append({"id": next.id, "moment": next.moment, "at": now, "end": -1, "hint": bool(next.get("hint", false))})

## The line being said stops and waits its turn again. `broken`: a danger broke it off (_hold_step drops it for the downed).
func _put_back(now: int, broken: bool) -> void:
	var again := current.duplicate()
	again.erase("undo")
	again["expires"] = now + EXPIRE_LONG_MS
	if broken:
		again["held_cut"] = true
	_cut()
	queue.append(again)
	_sort_queue()

## PO2: what is being said as he turns to this player (hold_start) goes down over FADE_MS and then waits, voice and caption,
## as a line does that his first clink breaks off (hold_all): so no cut word runs into the clink. A line that may start on
## his way (HOLD_EXEMPT) goes on. A caption with no voice stays: nothing on the screen tells of him.
const FADE_MS := 250
var _fade_at := -1
var _fade_db := {}   # player -> its own level

func _turn_step(now: int) -> void:
	var line := not current.is_empty() and not HOLD_EXEMPT.has(str(current.moment))
	var clip := _busy("clip")
	if _fade_at < 0:
		if not hold_start or hold_all or not (line or clip):
			return
		_fade_at = now
		for p: AudioStreamPlayer in [player if line else null, clip_player if clip else null]:
			if p != null:
				_fade_db[p] = p.volume_db
	if now - _fade_at < FADE_MS and not hold_all:
		for p: AudioStreamPlayer in _fade_db:
			p.volume_db = float(_fade_db[p]) + linear_to_db(maxf(0.001, 1.0 - float(now - _fade_at) / FADE_MS))
		return
	_fade_at = -1
	if line:
		_put_back(now, true)
	if clip:
		_break_clip(now)
	for p: AudioStreamPlayer in _fade_db:
		p.volume_db = _fade_db[p]
	_fade_db.clear()

## BC2: the floor's required job in two lines with no voice (client/job_view.gd): once nothing has been said or shown for
## BRIEF_AFTER_MS, so after the greeting and never under it; it stands alone, and chatter waits for it. A danger's line may
## still speak: then it goes, and comes back whole when that is over. "" takes it away.
func brief(text: String) -> void:
	_brief = text
	_brief_until = -1
	_silent_since = -1

func briefing() -> bool:
	return _brief != "" and _brief_until >= 0

func _brief_step(now: int) -> void:
	if _brief == "":
		return
	var others := now < _deal_until or not _deal_lines.is_empty() or now < caption_until
	if _calming(now) or not current.is_empty() or speaking() or _brief_until < 0 and others:
		_brief_until = -1
		_silent_since = -1
	elif _brief_until >= 0:
		if now >= _brief_until:
			brief("")
	elif _silent_since < 0 or hold_start:
		_silent_since = now
	elif now - _silent_since >= BRIEF_AFTER_MS:
		_brief_until = now + BRIEF_MS

## AV7A: whether chatter waits now for a warning, or for the calm after it.
func _calming(now: int) -> bool:
	return hold_all or now < _calm_until

## AV7A: each update, before anything may start (see CALM_MS). What the hold takes off besides the line being said
## (update): a dealt line and its clip (they come back whole), a hush, and a caption with no voice (it stands still).
func _hold_step(now: int) -> void:
	if hold_all and not _holding:
		_break_clip(now)
		_caption_cut = caption if _caption_mute and now < caption_until else ""
	elif _holding and not hold_all:
		_calm_until = now + CALM_MS
	if _calming(now) and _caption_mute and _hold_ms > 0 and caption_until > _hold_ms:
		caption_until += now - _hold_ms
	_holding = hold_all
	_hold_ms = now
	if hold_all or not _calming(now):
		return
	if catch_on:
		_calm_until = now + CALM_MS
	if me_down:
		# The run's end is told whatever broke it off.
		queue = queue.filter(func(q: Dictionary) -> bool: return not bool(q.get("held_cut", false)) or str(q.moment) == "wipe")
		if _deal_cut != "" and not _deal_lines.is_empty() and _deal_lines[0] == _deal_cut:
			_deal_lines.pop_front()
			_deal_ids.pop_front()
		if _caption_cut != "" and _caption_mute and caption == _caption_cut:
			caption_until = 0
		_deal_cut = ""
		_caption_cut = ""

## A dealt line goes back to be said again whole, and a hush is over.
func _break_clip(now: int) -> void:
	if now < _deal_until:
		_deal_lines.push_front(_deal_caption)
		_deal_ids.push_front(_deal_id)
		_deal_until = 0
		_deal_cut = _deal_caption
		_stop_clip()
	if now < _hush_until:
		_stop_clip()
		_hush_until = now

func _stop_clip() -> void:
	if not fake and clip_player != null:
		clip_player.stop()
	_fake_until["clip"] = 0

## Whether a line of `moment` is said although the voice is held.
func _may_speak_held(moment: String) -> bool:
	return not hold_all and HOLD_EXEMPT.has(moment)

## HINTS: ON / OFF (the Esc menu). Off drops the hints waiting; a hint already playing finishes.
func set_hints_on(on: bool) -> void:
	hints.enabled = on
	if not on:
		queue = queue.filter(func(q: Dictionary) -> bool: return not bool(q.get("hint", false)))
		_later = _later.filter(func(l: Dictionary) -> bool: return not Hints.is_hint(str(l.id)))
		_after_count.clear()
	_save()

func _load() -> void:
	if not persist or fake:
		return
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	var nights: Variant = JSON.parse_string(str(cf.get_value("hints", "nights", "{}")))
	hints.from_save({"enabled": bool(cf.get_value("hints", "enabled", true)), "nights": nights if nights is Dictionary else {}})

func _save() -> void:
	if not persist or fake:
		return
	var d := hints.to_save()
	var cf := ConfigFile.new()
	cf.set_value("hints", "enabled", d["enabled"])
	cf.set_value("hints", "nights", JSON.stringify(d["nights"]))
	cf.save(SAVE_PATH)
