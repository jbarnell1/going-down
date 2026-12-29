# Required jobs (BC1): on some floors the lift comes only when the floor's pay is recorded AND the floor's one job is
# done. This is the part every job shares; a job's own rules are a kind on the dangers' base (sim/dangers.gd), which gives
# it a place from the seed, its records on the wire and so the true state for whoever joins late or comes back.
#
# A job is asked for only in a run with jobs (Run.with_assignments; net/host_rules.gd `assignments`), and only on a floor
# where its records stand: a floor with no fair place for them has no job and its lift asks for the pay alone.
#
# Nothing is stored: what a job is at is read off its records, by the host for the lift (sim/run.gd _step_lift) and by
# every screen for its line (client/job_view.gd). So nothing can be out of step, and somebody leaving takes nothing along.
#
# To add a job: its kind in JOBS, and a branch in of().
extends RefCounted

const BedCount = preload("res://sim/dangers/bed_count.gd")
const Signatures = preload("res://sim/dangers/signatures.gd")
const TrackGap = preload("res://sim/dangers/track_gap.gd")
const TrunkTags = preload("res://sim/dangers/trunk_tags.gd")
const WrongAddress = preload("res://sim/dangers/wrong_address.gd")
const BorrowedLight = preload("res://sim/dangers/borrowed_light.gd")
const Effects = preload("res://sim/dangers/effects.gd")

## The kinds that are jobs.
const JOBS: Array[StringName] = [&"bed_count", &"signatures", &"track_gap", &"trunk_tags", &"wrong_address", &"borrowed_light"]

## What the signs say of each: its name, the lift's panel while it is open (short, so its two rows are drawn tall; client/lift.gd
## quota_layout), and a call refused for it.
const WORDS := {
	&"bed_count": ["BED COUNT", "BEDS NOT DONE.", "THE BED COUNT IS NOT DONE."],
	&"signatures": ["TWO SIGNATURES", "FORM NOT DONE.", "TWO SIGNATURES ARE NOT DONE."],
	&"track_gap": ["MISSING PIECE", "TRACK NOT DONE.", "MISSING PIECE NOT DONE."],
	&"trunk_tags": ["RING TEST", "TAG NOT HUNG.", "THE RING TEST IS NOT DONE."],
	&"wrong_address": ["CALL LINE", "CALL LINE DEAD.", "THE CALL LINE IS DEAD."],
	&"borrowed_light": ["BORROWED LIGHT", "POWER NOT BACK.", "THE POWER IS NOT BACK."],
}

## The floor's job as its records have it, or {}: {job, done, part, of} (how far along, of how much) and what its own
## screen needs. `records`: a DangerFloor's, or those of a world's "dangers" block.
static func of(records: Array) -> Dictionary:
	var reg := BedCount.register_of(records)
	if reg.is_empty():
		var parts := Signatures.parts_of(records)
		if parts.is_empty():
			for other: Callable in [_track, _ring, _line, _light]:
				var job: Dictionary = other.call(records)
				if not job.is_empty():
					return job
			return {}
		var filed := str(parts["form"]["state"]) == "filed"
		return {"job": &"signatures", "done": filed, "part": 2 if filed else (1 if Signatures.signed(parts["form"]) else 0), "of": 2}.merged(parts)
	var beds: Array[Dictionary] = []
	var read := 0
	for r: Dictionary in records:
		if str(r["kind"]) == "bed_count" and not BedCount.is_register(r):
			beds.append(r)
			read += 1 if int((r["n"] as Array)[BedCount.MARK]) != BedCount.UNREAD else 0
	return {"job": &"bed_count", "done": str(reg["state"]) == "done", "part": read, "of": beds.size(), "register": reg, "beds": beds}

## The missing piece: 1 while somebody has it or it lies where they left it, 2 once it is fitted.
static func _track(records: Array) -> Dictionary:
	var parts := TrackGap.parts_of(records)
	if parts.is_empty():
		return {}
	var gap := str(parts["gap"]["state"])
	var part := 2 if gap in ["fitted", "last", "whole"] else (0 if str(parts["elbow"]["state"]) == "home" else 1)
	return {"job": &"track_gap", "done": gap == "whole", "part": part, "of": 2}.merged(parts)

## The ring test: how many of its trunks have been struck. Which of them is hollow is said nowhere.
static func _ring(records: Array) -> Dictionary:
	var parts := TrunkTags.parts_of(records)
	if parts.is_empty():
		return {}
	return {"job": &"trunk_tags", "done": TrunkTags.done_of(parts), "part": TrunkTags.struck_of(parts), "of": parts.size(), "trunks": parts}

## The wrong address: how many of its exchanges are connected.
static func _line(records: Array) -> Dictionary:
	var parts := WrongAddress.parts_of(records)
	if parts.is_empty():
		return {}
	var through := WrongAddress.done_of(parts)
	return {"job": &"wrong_address", "done": through == parts.size(), "part": through, "of": parts.size(), "exchanges": parts}

## Borrowed light: `part` is the section with light, 0 to 2, or -1 while all have it.
static func _light(records: Array) -> Dictionary:
	var levers := BorrowedLight.levers_of(records)
	if levers.is_empty():
		return {}
	return {"job": &"borrowed_light", "done": str(BorrowedLight.newest(levers)["state"]) == "done", "part": BorrowedLight.lit(levers), "of": 3, "levers": levers}

static func of_floor(d: Effects.DangerFloor) -> Dictionary:
	return of(d.records) if d != null else {}

## Whether the floor's job still keeps the lift away.
static func missing(d: Effects.DangerFloor) -> bool:
	var job := of_floor(d)
	return not job.is_empty() and not bool(job["done"])

## Its name on every sign.
static func title(job: Dictionary) -> String:
	return WORDS[job.get("job", &"bed_count")][0]

## WR2: borrowed light before the power is cut: every lamp burns and there is nothing to send, so not a word of it, as on the
## first Reactor.
static func _mains_on(job: Dictionary) -> bool:
	return job.get("job") == &"borrowed_light" and not bool(job["done"]) and int(job["part"]) < 0

## What the lift's panel says while it is open.
static func open_text(job: Dictionary) -> String:
	if _mains_on(job):
		return ""
	return WORDS[job.get("job", &"bed_count")][1]

## Its line beside the floor's pay: what has been read, which is no count of what must be (two bands with one number are
## enough), and once the false bed is void, that it is done.
static func line(job: Dictionary) -> String:
	if job.is_empty():
		return ""
	if bool(job["done"]):
		return title(job) + " DONE"
	if job["job"] == &"track_gap":
		return "PIECE DROPPED" if str(job["elbow"]["state"]) == "lying" else ["PIECE MISSING", "PIECE FOUND", "PIECE FITTED"][job["part"]]
	if _mains_on(job):
		return ""
	if job["job"] == &"borrowed_light":
		return "LIGHT IN " + BorrowedLight.LETTERS[int(job["part"])]
	return {&"signatures": "SIGNED %d/%d", &"trunk_tags": "TRUNKS STRUCK %d/%d", &"wrong_address": "EXCHANGES %d/%d"}.get(job["job"], "BANDS READ %d/%d") % [job["part"], job["of"]]

## What the call panel says when only the job is missing, and when the pay is too.
static func refusal(job: Dictionary, short := 0) -> String:
	var what: String = WORDS[job.get("job", &"bed_count")][2]
	return what if short <= 0 else "%d MORE TO RECORD. %s" % [short, what]
