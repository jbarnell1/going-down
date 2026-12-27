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
const Effects = preload("res://sim/dangers/effects.gd")

## The kinds that are jobs.
const JOBS: Array[StringName] = [&"bed_count", &"signatures"]

## The floor's job as its records have it, or {}: {job, done, part, of} (how far along, of how much) and what its own
## screen needs. `records`: a DangerFloor's, or those of a world's "dangers" block.
static func of(records: Array) -> Dictionary:
	var reg := BedCount.register_of(records)
	if reg.is_empty():
		var parts := Signatures.parts_of(records)
		if parts.is_empty():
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

static func of_floor(d: Effects.DangerFloor) -> Dictionary:
	return of(d.records) if d != null else {}

## Whether the floor's job still keeps the lift away.
static func missing(d: Effects.DangerFloor) -> bool:
	var job := of_floor(d)
	return not job.is_empty() and not bool(job["done"])

## Its name on every sign.
static func title(job: Dictionary) -> String:
	return "TWO SIGNATURES" if job.get("job") == &"signatures" else "BED COUNT"

## What the lift's panel says while it is open: short, so its two rows are drawn tall (client/lift.gd quota_layout).
static func open_text(job: Dictionary) -> String:
	return "FORM NOT DONE." if job.get("job") == &"signatures" else "BEDS NOT DONE."

## Its line beside the floor's pay: what has been read, which is no count of what must be (two bands with one number are
## enough), and once the false bed is void, that it is done.
static func line(job: Dictionary) -> String:
	if job.is_empty():
		return ""
	return title(job) + " DONE" if bool(job["done"]) else ("SIGNED %d/%d" if job["job"] == &"signatures" else "BANDS READ %d/%d") % [job["part"], job["of"]]

## What the call panel says when only the job is missing, and when the pay is too.
static func refusal(job: Dictionary, short := 0) -> String:
	var what := ("%s ARE NOT DONE." if job.get("job") == &"signatures" else "THE %s IS NOT DONE.") % title(job)
	return what if short <= 0 else "%d MORE TO RECORD. %s" % [short, what]
