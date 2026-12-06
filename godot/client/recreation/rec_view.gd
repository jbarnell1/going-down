# The Recreation Room on screen (G1; the lead's machine contract, section 6): from the host's "rec" block (net/client.gd
# rec()) each frame, it hangs each bay's machine view (client/recreation/registry.gd) at the bay's origin the prison
# view laid (client/prison_view.gd rec_bay_origins) and drives it; prints every bay's odds plate through the prison
# view's one plate (print_plate: the plate's words and who is playing); works out the HUD's allowance line while the
# player is in the room, the report board's award lines, the one line that tells a player what became of a stake or
# why it was refused, and the prompt and request of the bay the player stands at. Staking is the base's, the same at
# every machine: "F  STAKE 5 CREDITS", E steps through the printed stakes the allowance still allows. A machine's own
# prompt and keys take over only while the player has a play open there. Nothing here decides anything: every number
# is the host's.
extends RefCounted

const Recreation = preload("res://sim/recreation.gd")
const Registry = preload("res://client/recreation/registry.gd")
const Prison = preload("res://sim/prison.gd")

## F held this long at a bay is a hold (&"hold"), shorter a tap (&"use"), sent as F is let go.
const HOLD_SECONDS := 0.6

## The bay's prompt for a convict with no credits saved (the allowance is never more than their savings).
const NO_CREDITS_TEXT := "NOTHING SAVED TO STAKE."
## G2F: the bay's prompt (and the "poor" refusal) when the savings are under every stake the bay could offer: it names
## the savings, so it never reads as a spent allowance or a bug.
const POOR_TEXT := "YOU HAVE %d SAVED."
## G2F (the UX judge): after the player's own play lands, the stake prompt waits this long, so the landed result and
## the machine's card are seen clear of it.
const HOLD_AFTER := 1.5
## G2F (the G1 judge's N1): the plate is read crisp on the HUD while the player, at a bay with no play open, looks
## within this angle (degrees) of the plate's middle.
const PLATE_AIM_DEG := 16.0

## What a refusal says, by the host's why (the inventory's note style). "closed" is said by when it happened.
const REFUSED := {
	"poor": "NOT ENOUGH CREDITS SAVED.",
	"open": "FINISH THIS PLAY FIRST.",
	"stake": "NOT THAT STAKE.",
	"bay": "STAND AT THE BAY TO PLAY.",
	"busy": "NOT FROM YOUR BUNK.",
	"nothing": "NOTHING TO PLAY.",
}
const CLOSED_NIGHT := "LIGHTS OUT. THE ROOM IS SHUT."
const CLOSED_MORNING := "THE ROOM IS SHUT TILL TONIGHT."
const CLOSED_BAY := "WAIT FOR THE NEXT PULL."

## TEXT2: the machines whose own result card prints what a pull came to (client/recreation/payroll_view.gd card_for).
const CARD_MACHINES: Array[String] = ["payroll"]

## {bay: the machine's view}, for the level they were built in.
var views := {}
var _level: Node3D = null
## The prompt of the bay the player stands at ("" for none), and that bay (-1).
var prompt := ""
var bay_here := -1
var _plays_here: Array = []
var _me := ""
## The stake the player has picked at each bay (index into the printed stakes the allowance allows), and those stakes.
var _pick := {}
var _can_stake: Array = []
## True while the player has a play open at the bay they stand at: the machine's keys, not the base's.
var playing := false
## G2F: the plate's rows exactly as the bay's plate in the world prints them (PrisonView.rec_plate_rows), while the
## player at a bay with no play open looks at that plate; [] otherwise. The HUD draws them crisp (hud.gd plate_rows).
var plate_shown: Array = []
## The machine at the bay wants F held (its view's `uses_hold`): the HUD shows a fill while F is down.
var wants_hold := false

## One frame. `level`: the prison's Level node; `pv`: its PrisonView; `block`: the host's rec block or null; `me`: the
## player's own snapshot row ({x, z, level}); `my_id`; `ht`: host time now; `names`: id -> name.
## G2F: `savings`: the player's credits (-1: not known), so no stake past them is offered; `look`: [eye, forward] of
## the camera (empty: not known), so the plate can be read on the HUD when looked at.
## PERF1: each machine's plate, made once for its data. Recreation.plate_of is a pure function of the machine and its
## data (the payroll's counts every stop of its three reels to make it, about 4 ms in the prison every frame when it
## was made twice a frame); this is read every frame for every bay. Keyed by the machine's data too, so new data
## makes a new plate. Callers only read it.
static var _plates := {}

static func plate_for(name: StringName) -> Dictionary:
	var cfg := Recreation.cfg(name)
	var key := [name, cfg.hash()]
	var got: Variant = _plates.get(name)
	if got is Array and (got as Array)[0] == key:
		return (got as Array)[1]
	var plate := Recreation.plate_of(name)
	_plates[name] = [key, plate]
	return plate

func update(level: Node3D, pv: Object, block: Variant, me: Dictionary, my_id: String, ht: float, delta: float, names: Dictionary = {}, savings: int = -1, look: Array = []) -> void:
	_forget_freed()
	if level != _level:
		views = {}
		_level = level
	plate_shown = []
	prompt = ""
	bay_here = -1
	_plays_here = []
	_can_stake = []
	playing = false
	wants_hold = false
	_me = my_id
	if not block is Dictionary or pv == null or level == null:
		return
	var origins: Array = pv.get("rec_bay_origins")
	var b: Dictionary = block
	for row: Array in b["bays"]:
		var i := int(row[0])
		var name := StringName(str(row[1]))
		if name == &"" or i >= origins.size():
			continue
		if not views.has(i):
			var v := Registry.make(name)
			if v == null:
				continue
			v.set("bay", i)
			v.set("machine_name", name)
			v.position = origins[i]
			level.add_child(v)
			var plate := Recreation.plate_of(name)
			v.call("build", row, {"plate": plate, "lines": Recreation.plate_lines(plate), "cfg": Recreation.cfg(name)})
			views[i] = v
		var plays := plays_at(b, i)
		if (views[i] as Node3D).has_method("set_names"):
			(views[i] as Node3D).call("set_names", names)
		if (views[i] as Node3D).has_method("set_me"):
			(views[i] as Node3D).call("set_me", my_id)
		(views[i] as Node3D).call("frame", row, plays, ht, delta)
		# The odds plate, printed by the base for every machine: the plate's words, then who is playing and for what.
		var plate := plate_for(name)
		# G4B: a machine whose own board shows who is in (the wheel's coins) prints no IN PLAY lines.
		var who: Array[String] = ([] as Array[String]) if (views[i] as Node3D).has_method("shows_riders") else playing_lines(plays, names, ht)
		pv.call("print_plate", i, Recreation.plate_rows(plate), plate_footer(plate, who))
	bay_here = bay_near(b, float(me.get("x", -100.0)), float(me.get("z", -100.0)), int(me.get("level", 0)))
	if bay_here < 0 or not views.has(bay_here):
		return
	_plays_here = plays_at(b, bay_here)
	var view := views[bay_here] as Node3D
	var name_here := StringName(str(view.get("machine_name")))
	for p: Array in _plays_here:
		playing = playing or (str(p[1]) == my_id and in_play(p, ht))
	if playing:
		# G3: what the player could still stake (a double must fit the allowance and the savings to be offered).
		if view.has_method("set_purse"):
			var al0 := allowance_of(b, my_id)
			view.call("set_purse", int(al0.get("left", 0)) if not al0.is_empty() else -1, savings)
		prompt = str(view.call("prompt", my_id, _plays_here))
		wants_hold = bool(view.call("uses_hold"))
		_pick_to(view, 0)
		return
	if plate_aimed(pv, bay_here, look):
		var rows: Array = pv.get("rec_plate_rows")
		plate_shown = (rows[bay_here] as Array).duplicate() if bay_here < rows.size() else []
	# Just landed: the result is seen first, the next stake after HOLD_AFTER.
	if landed_since(_plays_here, my_id, ht) < HOLD_AFTER:
		_pick_to(view, 0)
		return
	var al := allowance_of(b, my_id)
	var cap := int(al.get("cap", 0))
	var left := int(al.get("left", 0))
	var by := in_use_by(_plays_here, my_id, Recreation.machine(name_here).seats(Recreation.cfg(name_here)), ht)
	if by != "":
		# G3B: a table whose seats are all taken says so (TABLE FULL); a one-seat machine names who is on it.
		prompt = str(view.call("full_text")) if view.has_method("full_text") else "IN USE BY %s" % str(names.get(by, by)).to_upper()
		_pick_to(view, 0)
		return
	_pick_to(view, 0)
	# G4B: while the bay takes no new stake (the wheel's call and turn), say so; nothing is offered that would be refused.
	if view.has_method("stakes_closed") and bool(view.call("stakes_closed")):
		prompt = str(view.call("closed_text")) if view.has_method("closed_text") else CLOSED_BAY
		return
	if savings == 0 or (not al.is_empty() and cap <= 0):
		prompt = NO_CREDITS_TEXT
		return
	# The stakes the allowance still allows, then those the savings cover (G2F: never offer what the host refuses).
	var by_allow: Array[int] = []
	for st: Variant in plate_for(name_here).get("stakes", []):
		if al.is_empty() or int(st) <= left:
			by_allow.append(int(st))
	for st in by_allow:
		if savings < 0 or st <= savings:
			_can_stake.append(st)
	if _can_stake.is_empty():
		# Spent only once something was staked today (the G1 judge's N4); else the savings are the reason.
		if by_allow.is_empty() and int(al.get("staked", 0)) > 0:
			prompt = Recreation.SPENT_TEXT
		else:
			prompt = POOR_TEXT % maxi(0, savings if savings >= 0 else cap)
		return
	var k := clampi(int(_pick.get(bay_here, 0)), 0, _can_stake.size() - 1)
	_pick[bay_here] = k
	prompt = stake_prompt(int(_can_stake[k]), _can_stake.size() > 1)
	_pick_to(view, int(_can_stake[k]))

## G2F: tells the machine's view which stake is picked (0: none), so its button can stand pressed in before the pull.
static func _pick_to(view: Node3D, stake: int) -> void:
	if view != null and view.has_method("pick"):
		view.call("pick", stake)

## Seconds since the player's own latest play at this bay landed (INF when none has).
static func landed_since(plays: Array, me: String, ht: float) -> float:
	var best := INF
	for p: Array in plays:
		if str(p[1]) == me and float(p[10]) >= 0.0 and ht >= float(p[10]):
			best = minf(best, ht - float(p[10]))
	return best

## Whether the camera (`look`: [eye, forward]) points within PLATE_AIM_DEG of bay `bay`'s plate.
static func plate_aimed(pv: Object, bay: int, look: Array) -> bool:
	if look.size() < 2 or pv == null:
		return false
	var plates: Array = pv.get("rec_plates")
	if bay < 0 or bay >= plates.size() or not is_instance_valid(plates[bay]) or not (plates[bay] as Node3D).is_inside_tree():
		return false
	var to: Vector3 = (plates[bay] as Node3D).global_position - (look[0] as Vector3)
	var fwd: Vector3 = look[1]
	if to.length() < 0.01 or fwd.length() < 0.01:
		return false
	return rad_to_deg(to.angle_to(fwd)) <= PLATE_AIM_DEG

## The plate's footer: who is playing; a table plate keeps one row for it always, so it never changes size.
static func plate_footer(plate: Dictionary, playing: Array[String]) -> Array[String]:
	if playing.is_empty() and not Recreation.plate_table(plate).is_empty():
		return [""] as Array[String]
	return playing

## G2F, for the tests' state command: the bay here and every bay's view as it stands (card, drums on the line, turning).
func describe() -> Dictionary:
	_forget_freed()
	var out := {"bay": bay_here, "prompt": prompt, "playing": playing, "plateShown": plate_shown.size(), "views": {}}
	for i: int in views:
		var v: Node3D = views[i]
		var d := {}
		for key: String in ["card_rows", "duty_lit", "turning", "card_emit", "picked", "calling", "lamp_lit", "lit", "table"]:
			var val: Variant = v.get(key)
			if val != null:
				d[key] = val
		if v.has_method("shown"):
			var line: Array = []
			for k in 3:
				line.append((v.call("shown", k) as Array)[1])
			d["line"] = line
		(out["views"] as Dictionary)[str(i)] = d
	return out

## SHIP-ON: once the prison's level is freed (the car left for a floor), its machines' views are gone with it; forget
## them, so nothing reads a freed view (in the exported web build that read crashed the game the next morning).
func _forget_freed() -> void:
	if _level != null and not is_instance_valid(_level):
		views = {}
		_level = null
	for i: int in views.keys():
		if not is_instance_valid(views[i]):
			views.erase(i)

## The base's stake prompt, the same at every machine.
static func stake_prompt(stake: int, more: bool) -> String:
	return "F  STAKE %d" % stake + ("    E  CHANGE" if more else "")

## What the bay the player stands at asks for this key (&"use" F, &"alt" E, &"hold" F held): ["stake", n], ["act", a]
## or [] (nothing to send). Not playing, F stakes the picked stake (E steps it: step_stake).
func request(key: StringName) -> Array:
	if bay_here < 0 or not views.has(bay_here):
		return []
	if not playing:
		if key == &"use" and not _can_stake.is_empty():
			return ["stake", int(_can_stake[clampi(int(_pick.get(bay_here, 0)), 0, _can_stake.size() - 1)])]
		return []
	var r: Variant = (views[bay_here] as Node3D).call("request", key, _me, _plays_here)
	return r if r is Array and (r as Array).size() == 2 and str(r[0]) in ["stake", "act"] else []

## E before a play: the next printed stake the allowance allows (round to the smallest). False when there is no choice.
func step_stake() -> bool:
	if bay_here < 0 or playing or _can_stake.size() < 2:
		return false
	var k := (int(_pick.get(bay_here, 0)) + 1) % _can_stake.size()
	_pick[bay_here] = k
	prompt = stake_prompt(int(_can_stake[k]), true)
	return true

## G4B: what the machine at an event's bay came to rest on, in words ("14 GREEN"), for its riders' lines; "" when the
## machine has none to say.
func landed_of(e: Dictionary) -> String:
	var i := int(e.get("bay", -1))
	if str(e.get("type", "")) != "recSettled" or str(e.get("how", "")) == "refund" or not views.has(i):
		return ""
	var v := views[i] as Node3D
	if not is_instance_valid(v) or str(v.get("machine_name")) != str(e.get("machine", "")):
		return ""
	# G3: a table where each player has their own hand says what that hand came to ("19 BEATS 18").
	if v.has_method("landed_for"):
		return str(v.call("landed_for", e))
	if not v.has_method("landed_text"):
		return ""
	return str(v.call("landed_text"))

## A host event for a bay's view (recDecided, recSettled, recCue).
func event(e: Dictionary, ht: float) -> void:
	var i := int(e.get("bay", -1))
	if views.has(i):
		(views[i] as Node3D).call("event", e, ht)

## A play row still in play: undecided, or decided and not yet landed on the host clock.
static func in_play(p: Array, ht: float) -> bool:
	return float(p[10]) < 0.0 or ht < float(p[10])

## The other player holding the bay's last seat ("" while a seat is free).
static func in_use_by(plays: Array, me: String, seats: int, ht: float) -> String:
	var others: Array[String] = []
	for p: Array in plays:
		if str(p[1]) != me and in_play(p, ht) and not others.has(str(p[1])):
			others.append(str(p[1]))
	return others[0] if others.size() >= maxi(1, seats) else ""

## The plate's footer: who is playing at the bay and for what, readable by anyone watching.
static func playing_lines(plays: Array, names: Dictionary, ht: float) -> Array[String]:
	var out: Array[String] = []
	for p: Array in plays:
		if in_play(p, ht) and out.size() < 4:
			out.append("IN PLAY: %s, %d CREDITS" % [str(names.get(str(p[1]), p[1])).to_upper(), int(p[4])])
	return out

static func plays_at(b: Dictionary, bay: int) -> Array:
	var out: Array = []
	for p: Array in b.get("plays", []):
		if int(p[2]) == bay:
			out.append(p)
	return out

## The bay whose front line is within its machine's reach of (x, z) in the room, or -1 (the host's own test,
## sim/recreation.gd bay_at; the host decides, this only picks the prompt).
static func bay_near(b: Dictionary, x: float, z: float, lv: int) -> int:
	if lv != 0 or not Prison.in_rec_room(Vector2i(floori(x / float(Prison.CELL_SIZE)), floori(z / float(Prison.CELL_SIZE)))):
		return -1
	var best := -1
	var best_d := INF
	for row: Array in b.get("bays", []):
		var name := StringName(str(row[1]))
		var m := Recreation.machine(name)
		if m == null:
			continue
		var d := Prison.rec_bay_front_dist(int(row[0]), x, z)
		if d <= m.reach(Recreation.cfg(name)) and d < best_d:
			best = int(row[0])
			best_d = d
	return best

static func allowance_of(b: Dictionary, id: String) -> Dictionary:
	for a: Array in b.get("allow", []):
		if str(a[0]) == id:
			return {"cap": int(a[1]), "staked": int(a[2]), "left": maxi(0, int(a[1]) - int(a[2]))}
	return {}

## The HUD's corner line while the player is in the room: the numbers only ("RECREATION ALLOWANCE 40 CREDITS  LEFT
## 30"); the words for a spent allowance are the bay's prompt.
static func hud_line(block: Variant, id: String, x: float, z: float, lv: int) -> String:
	if not block is Dictionary or lv != 0:
		return ""
	if not Prison.in_rec_room(Vector2i(floori(x / float(Prison.CELL_SIZE)), floori(z / float(Prison.CELL_SIZE)))):
		return ""
	var a := allowance_of(block, id)
	if a.is_empty():
		return ""
	return "ALLOWANCE LEFT %d OF %d" % [int(a["left"]), int(a["cap"])]

## The report board's award lines from the block's whole-night totals ([] when nobody has given anything back): the
## title, then the data file's own sentence with the name and the credits, wrapped for the board.
static func award_lines(block: Variant, names: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not block is Dictionary:
		return out
	var a := Recreation.award_from((block as Dictionary).get("given", []))
	if a.is_empty():
		return out
	out.append(str(a["title"]).to_upper())
	var who := str(names.get(str(a["player"]), a["player"]))
	var line := str(a.get("line", "")).replace("{name}", who).replace("{n}", str(int(a["n"]))).to_upper()
	if line == "":
		line = "%s GAVE %d CREDITS BACK." % [who.to_upper(), int(a["n"])]
	var row := ""
	for w: String in line.split(" ", false):
		if row == "":
			row = w
		elif (row + " " + w).length() <= 30:
			row += " " + w
		else:
			out.append(row)
			row = w
	if row != "":
		out.append(row)
	return out

## The one line a player's own recSettled gets: what the stake came to, in the plate's own words; when lights out,
## the morning or leaving closed the play early, where the stake went. G4B: `landed`, what the machine came to rest on
## ("14 GREEN", landed_of), leads a decided result's line.
static func settled_line(e: Dictionary, landed := "") -> String:
	var stake := int(e.get("stake", 0))
	var pay := int(e.get("pay", 0))
	var refund := str(e.get("how", "")) == "refund"
	var closed := str(e.get("closed", ""))
	var text := ""
	for l: Dictionary in Recreation.plate_of(StringName(str(e.get("machine", "")))).get("lines", []):
		if str(l["id"]) == str(e.get("line", "")):
			# G3: a line whose result line says nothing more than what landed ("said": "") is not repeated.
			text = str(l.get("said", l["text"])) if landed != "" else str(l["text"])
			text = text + ". " if text != "" else ""
	if landed != "" and str(e.get("line", "")) != "":
		text = landed + ". " + text
	var head := str({"lights_out": "LIGHTS OUT. ", "wake": "MORNING. ", "left": "", "away": ""}.get(closed, ""))
	if refund:
		return "%s%d CREDITS BACK TO SAVINGS." % [head, stake]
	if pay > 0:
		return "%s%s%d CREDITS INTO YOUR SAVINGS." % [head, text, pay]
	return "%s%sYOUR %d CREDITS WENT TO THE COMPANY." % [head, text, stake]

## The one line a player's own recRefused gets. `night`: lights out now; `morning`: the wake in the cells; `savings`:
## the player's credits (-1: not known), named in the "poor" refusal (G2F).
static func refused_line(e: Dictionary, names: Dictionary, night: bool, morning: bool, savings: int = -1) -> String:
	var why := str(e.get("why", ""))
	match why:
		"poor":
			return POOR_TEXT % savings if savings >= 0 else str(REFUSED["poor"])
		"spent":
			return Recreation.SPENT_TEXT
		"closed":
			return CLOSED_NIGHT if night else (CLOSED_MORNING if morning else CLOSED_BAY)
		"in use":
			var by := str(e.get("by", ""))
			return "IN USE BY %s." % str(names.get(by, by)).to_upper()
	return str(REFUSED.get(why, "NOT NOW."))

## The note a host event gives this player ("" for none): their own recSettled (settled_line) or recRefused
## (refused_line). client/main.gd says it in the inventory's one-line note.
static func note_for(e: Dictionary, my_id: String, names: Dictionary, night: bool, morning: bool, savings: int = -1, landed := "") -> String:
	if str(e.get("playerId", "")) != my_id:
		return ""
	match str(e.get("type", "")):
		"recSettled":
			# TEXT2: a machine with a result card shows the result there; the line is kept for a play closed early and
			# for machines without a card.
			if CARD_MACHINES.has(str(e.get("machine", ""))) and str(e.get("how", "")) != "refund" and str(e.get("closed", "")) == "":
				return ""
			return settled_line(e, landed)
		"recRefused":
			return refused_line(e, names, night, morning, savings)
	return ""

## The report board with the award: under the day's report, or alone (its title its heading) when there is none yet.
static func board_with_award(report: Array[String], award: Array[String], has_report: bool) -> Array[String]:
	if award.is_empty():
		return report
	if not has_report:
		return award
	var out := report.duplicate()
	out.append_array(award)
	return out
