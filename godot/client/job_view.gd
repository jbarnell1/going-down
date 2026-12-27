# The floor's required job on the screen (BC1; sim/assignment.gd). Everything here is read off the host's records in the
# newest snapshot, so whoever joins late or comes back has the same line and the same list as the rest.
#  - Beside the floor's pay: "BANDS READ 2/6", then "BED COUNT DONE" (client/hud.gd job_line).
#  - What anybody has read stays readable for everybody (job_rows): the register's numbers and each band's number and date.
#    It shows for some seconds when something new is on it, and while DISPLAY (Tab) is held.
#  - On arrival, after the greeting, two lines say what to do (client/announcer.gd brief), and a caption when it is done:
#    no line is recorded for either.
#  - The lift's call panel names it (client/quota_view.gd panel_text).
#  - The health bar on a floor that has no other use for it: only while the host says yours is below full (sim/run.gd health).
# Which band is the false one is never said here: the two dates stand in the list, and the crew decides.
extends RefCounted

const Assignment = preload("res://sim/assignment.gd")
const Rules = preload("res://sim/dangers/bed_count.gd")
const Signatures = preload("res://sim/dangers/signatures.gd")

## Two rows at the size of any caption (client/hud.gd BRIEF_COLS).
const ARRIVED := "Bed count: find the register, check wristbands.\nOne number appears twice: void the later date."
const DONE_CALL := "The bed count is done. The car may be called."
const DONE_PAY := "The bed count is done. The floor's pay is still short."
const SIGN_ARRIVED := "Two signatures: stamp the form at both desks.\nThe ink dries. Stand at the second to warm it."
const SIGN_CALL := "The form is signed. The car may be called."
const SIGN_PAY := "The form is signed. The floor's pay is still short."
const MONTHS: Array[String] = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
const DAYS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
## The numbers of the register in one row.
const IN_A_ROW := 3

## The job as the newest snapshot has it ({} for none), the floor it was told for and whether its end was told.
var job := {}
## AX1: the host's clock, for what runs out.
var host_now := 0.0
var _told := ""
var _told_done := false
var _briefed := false

## Day `n` of the year (1 to 365) as it stands on a band.
static func date_of(n: int) -> String:
	var left := clampi(n, 1, 365)
	for m in 12:
		if left <= DAYS[m]:
			return "%d %s" % [left, MONTHS[m]]
		left -= DAYS[m]
	return ""

## AX1: how long the ink is wet yet and how long desk 2 still needs, one over the other for whoever wonders whether it will do, and
## that the form lies on the floor. Nothing before the first stamp or after the second.
static func strip_rows(j: Dictionary, t: float) -> PackedStringArray:
	var out := PackedStringArray()
	var form: Dictionary = j["form"]
	if bool(j["done"]) or not Signatures.signed(form):
		return out
	var left := Signatures.wet_left(form, t)
	var needs := Signatures.warm_left(j["two"], t)
	out.append("INK DRY. FIND THE BLOTTER" if left <= 0.0 else "INK DRY IN %d S" % maxi(1, floori(left)))
	out.append("DESK 2 WARM" if needs <= 0.0 else "DESK 2 %s %d S" % ["WARM IN" if str(j["two"]["state"]) == "warming" else "COLD. NEEDS", ceili(needs)])
	if str(form["state"]) == "lying":
		out.append("FORM DROPPED")
	return out

## What has been read, a row each.
static func rows_of(j: Dictionary, t := 0.0) -> PackedStringArray:
	var out := PackedStringArray()
	if j.is_empty():
		return out
	if j["job"] == &"signatures":
		return strip_rows(j, t)
	var listed: Array = ((j["register"] as Dictionary)["n"] as Array).filter(func(v: Variant) -> bool: return int(v) > 0)
	for i in range(0, listed.size(), IN_A_ROW):
		out.append(("REGISTER  " if i == 0 else "          ") + "  ".join(listed.slice(i, i + IN_A_ROW).map(func(v: Variant) -> String: return str(int(v)))))
	for b: Dictionary in j["beds"]:
		var n: Array = b["n"]
		var mark := int(n[Rules.MARK])
		if mark == Rules.UNREAD:
			continue
		out.append("BED %d  %d  %6s%s" % [int(n[Rules.PLATE]), int(n[Rules.NUMBER]), date_of(int(n[Rules.DAY])), "  VOID" if mark == Rules.VOIDED else ("  NOT FALSE" if mark == Rules.NOT_FALSE else "")])
	if str((j["register"] as Dictionary)["state"]) == "jam":
		out.append("STAMP JAMMED")
	return out

## One frame. `block`: the snapshot's "dangers" block (or null); `floor_key`: the day and the floor; told once the car's doors
## have opened on it; `met`: its pay is recorded.
func update(block: Variant, floor_key: String, phase: String, met: bool, hud: Object, announcer: Object) -> void:
	job = Assignment.of((block as Dictionary).get("r", [])) if block is Dictionary and not phase in ["riding", "ended"] else {}
	hud.set("job_line", Assignment.line(job))
	hud.set("job_done", not job.is_empty() and bool(job["done"]))
	hud.set("job_rows", rows_of(job, host_now))
	var signs: bool = job.get("job") == &"signatures"
	if job.is_empty() and _briefed:
		_briefed = false
		announcer.call("brief", "")   # the floor is left: not a word of its job in the car
	if job.is_empty() or phase == "arriving":
		return
	if _told != floor_key:
		_told = floor_key
		_told_done = bool(job["done"])
		if not _told_done:
			_briefed = true
			announcer.call("brief", SIGN_ARRIVED if signs else ARRIVED)
	elif bool(job["done"]) and not _told_done:
		_told_done = true
		announcer.call("brief", "")
		if met:
			announcer.call("job_done_said", SIGN_CALL if signs else DONE_CALL)
		else:
			announcer.call("deal_say", SIGN_PAY if signs else DONE_PAY)

## My health for the bar on a floor with a job, or -1 for no bar: only on my feet and only below full. `row`: the snapshot's
## mySeek.
static func health_shown(j: Dictionary, row: Variant, status: String) -> float:
	var h := float((row as Dictionary).get("health", 100.0)) if row is Dictionary else 100.0
	return h if not j.is_empty() and status == "ok" and h < 100.0 else -1.0

## Whether the block's job still keeps the lift away.
static func missing_in(block: Variant) -> bool:
	var j := Assignment.of((block as Dictionary).get("r", [])) if block is Dictionary else {}
	return not j.is_empty() and not bool(j["done"])

func reset() -> void:
	job = {}
	_told = ""
	_told_done = false
	_briefed = false
